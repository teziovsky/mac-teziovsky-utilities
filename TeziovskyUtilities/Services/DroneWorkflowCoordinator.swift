import AppKit
import Foundation

@MainActor
@Observable
final class DroneWorkflowCoordinator {
    private(set) var phase: DroneWorkflowPhase = .validateLayout
    private(set) var validationResult: DroneProjectValidationResult?
    private(set) var uncompressedExports: [DroneUncompressedExport] = []
    private(set) var selectedPreset: String = ""
    private(set) var projectDirectoryPath: String?
    private(set) var previewError: String?
    /// "Open DaVinci Resolve" found no app; the step points to Settings.
    private(set) var resolveIsMissing = false

    let finalizer: DroneFinalizer
    let compressionSession = HandBrakeCompressionSession()
    let presetLoader = HandBrakePresetLoader()

    private(set) var config: DroneFinalizeConfig = .default
    private var projectDirectory: URL?

    var hasProject: Bool { projectDirectory != nil }

    init(finalizer: DroneFinalizer? = nil) {
        self.finalizer = finalizer ?? DroneFinalizer()
        // Finalize steps finish asynchronously; follow the finalizer instead of polling it.
        self.finalizer.onStepChange = { [weak self] step in self?.finalizerStepChanged(to: step) }
        compressionSession.onFinish = { [weak self] in self?.compressionFinished() }
    }

    private func finalizerStepChanged(to step: DroneFinalizeStep) {
        if step == .done, phase == .finalize {
            phase = .done
        } else if step != .done, phase == .done {
            phase = .finalize
        }
    }

    func loadProject(projectDirectory: URL, config: DroneFinalizeConfig) {
        reset()
        self.config = config
        self.projectDirectory = projectDirectory
        projectDirectoryPath = projectDirectory.path

        let didAccess = projectDirectory.startAccessingSecurityScopedResource()
        defer { if didAccess { projectDirectory.stopAccessingSecurityScopedResource() } }

        let result = DroneProjectValidator.validate(projectDirectory: projectDirectory, config: config)
        validationResult = result

        if result.canContinue {
            previewError = nil
            phase = .validateLayout
        } else {
            previewError = result.messages.joined(separator: "\n")
        }
    }

    func createMissingOrientationDirectories() {
        guard let projectDirectory, var layoutMode = validationResult?.layoutMode else { return }
        // A flat project has neither folder yet; asking for them means both.
        if layoutMode == .flat { layoutMode = .oriented(vertical: true, horizontal: true) }
        let didAccess = projectDirectory.startAccessingSecurityScopedResource()
        defer { if didAccess { projectDirectory.stopAccessingSecurityScopedResource() } }
        do {
            try DroneProjectValidator.createMissingOrientationDirectories(
                projectDirectory: projectDirectory,
                config: config,
                layoutMode: layoutMode
            )
            validationResult = DroneProjectValidator.validate(projectDirectory: projectDirectory, config: config)
            previewError = validationResult?.status == .invalid
                ? validationResult?.messages.joined(separator: "\n")
                : nil
        } catch {
            previewError = error.localizedDescription
        }
    }

    func continueFromValidation() {
        guard validationResult?.canContinue == true else { return }
        phase = .waitForResolve
    }

    func openDaVinciResolve() {
        guard let url = DroneToolPaths.resolveDaVinciResolve(configuredPath: config.resolveAppPath) else {
            resolveIsMissing = true
            return
        }
        resolveIsMissing = false
        NSWorkspace.shared.open(url)
    }

    func finishResolveEditing() {
        phase = .scanExport
        refreshExportScan()
    }

    /// Steps whose content comes from the disk or HandBrake and can be re-read.
    var canRefreshCurrentStep: Bool {
        hasProject && [.validateLayout, .scanExport, .pickPreset].contains(phase)
    }

    func refreshCurrentStep() {
        guard let projectDirectory, canRefreshCurrentStep else { return }
        switch phase {
        case .validateLayout:
            loadProject(projectDirectory: projectDirectory, config: config)
        case .scanExport:
            refreshExportScan()
        case .pickPreset:
            presetLoader.load(config: config)
        default:
            break
        }
    }

    func refreshExportScan() {
        guard let projectDirectory else { return }
        let didAccess = projectDirectory.startAccessingSecurityScopedResource()
        defer { if didAccess { projectDirectory.stopAccessingSecurityScopedResource() } }

        do {
            uncompressedExports = try DroneExportScanner.uncompressedExports(
                projectDirectory: projectDirectory,
                config: config
            )
            previewError = nil
        } catch {
            previewError = error.localizedDescription
            uncompressedExports = []
        }
    }

    func continueFromScan() {
        if uncompressedExports.isEmpty {
            beginFinalize()
        } else {
            phase = .pickPreset
            if !AppSettings.droneLastHandBrakePreset.isEmpty {
                selectedPreset = AppSettings.droneLastHandBrakePreset
            }
            presetLoader.load(config: config)
        }
    }

    func selectPreset(_ preset: String) {
        selectedPreset = preset
    }

    func continueFromPresetPicker() {
        guard !selectedPreset.isEmpty else { return }
        AppSettings.droneLastHandBrakePreset = selectedPreset
        phase = .compress
        startCompression()
    }

    /// A clean run moves on to Merge dates; a cancelled one returns to the preset. With failures the
    /// compress step stays open, so they are seen before going on.
    private func compressionFinished() {
        guard phase == .compress, let progress = compressionSession.progress else { return }
        if progress.wasCancelled {
            refreshExportScan()
            phase = .pickPreset
        } else if compressionSession.failures.isEmpty {
            continueFromCompression()
        }
    }

    func startCompression() {
        guard let projectDirectory, !selectedPreset.isEmpty else { return }
        compressionSession.compressAll(
            projectDirectory: projectDirectory,
            exports: uncompressedExports,
            config: config,
            preset: selectedPreset,
            importGUIPresets: presetLoader.includesGUIPresets
        )
    }

    func continueFromCompression() {
        refreshExportScan()
        beginFinalize()
    }

    func beginFinalize() {
        guard let projectDirectory else { return }
        phase = .finalize
        finalizer.loadProject(projectDirectory: projectDirectory, config: config)
    }

    func performFinalizeStep() {
        finalizer.performCurrentStep()
    }

    var canUndoFinalizeStep: Bool {
        (phase == .finalize || phase == .done) && finalizer.canUndo && !finalizer.isRunning
    }

    /// Reverts the last finalize step (restores trashed files, undoes renames and moves).
    /// Deliberately separate from `goBack()`, which only navigates.
    func undoLastFinalizeStep() {
        guard canUndoFinalizeStep else { return }
        finalizer.goBack()
    }

    /// Navigates to the previous phase. Never touches files: once a finalize step has changed
    /// the project, going back requires the explicit `undoLastFinalizeStep()`.
    func goBack() {
        guard canGoBack else { return }
        switch phase {
        case .validateLayout:
            break
        case .waitForResolve:
            phase = .validateLayout
        case .scanExport:
            phase = .waitForResolve
        case .pickPreset:
            phase = .scanExport
        case .compress:
            phase = .pickPreset
        case .finalize:
            phase = .scanExport
            refreshExportScan()
        case .done:
            break
        }
    }

    /// A step row in the sidebar: back to an earlier phase, under the same rules as `goBack()`.
    func goBack(toPhase index: Int) {
        guard canGoBack, let target = DroneWorkflowPhase(rawValue: index), target.rawValue < phase.rawValue else {
            return
        }
        phase = target
        if target == .scanExport { refreshExportScan() }
    }

    var canGoBack: Bool {
        switch phase {
        case .validateLayout, .done:
            return false
        case .finalize:
            return !finalizer.canUndo
        default:
            return true
        }
    }

    func reset() {
        compressionSession.cancel()
        finalizer.reset()
        phase = .validateLayout
        validationResult = nil
        uncompressedExports = []
        selectedPreset = ""
        projectDirectory = nil
        projectDirectoryPath = nil
        previewError = nil
        resolveIsMissing = false
        config = .default
    }
}
