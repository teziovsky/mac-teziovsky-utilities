import AppKit
import SwiftUI

struct DroneModeView: View {
    @Environment(AppState.self) private var appState
    @State private var pendingDestructiveStep: DroneFinalizeStep?

    var workflow: DroneWorkflowCoordinator
    private var finalizer: DroneFinalizer { workflow.finalizer }
    private var config: DroneFinalizeConfig { AppSettings.droneFinalizeConfig }

    private static let topID = "drone-top"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content
            }
            .onChange(of: workflow.phase) { _, _ in scrollToTop(proxy) }
            .onChange(of: finalizer.step) { _, _ in scrollToTop(proxy) }
        }
        .navigationTitle(AppBranding.droneModeTitle)
        // The content's large header names the workflow, like Reminders' list title; the
        // window keeps the title for the Window menu and Mission Control.
        .toolbar(removing: .title)
        .toolbar {
            toolbarContent
        }
        .confirmationDialog(
            pendingDestructiveStep.map { "\($0.actionTitle)?" } ?? "",
            isPresented: Binding(
                get: { pendingDestructiveStep != nil },
                set: { if !$0 { pendingDestructiveStep = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingDestructiveStep
        ) { step in
            Button(step.actionTitle, role: .destructive) {
                pendingDestructiveStep = nil
                workflow.performFinalizeStep()
            }
            Button("Cancel", role: .cancel) {
                pendingDestructiveStep = nil
            }
            .keyboardShortcut(.defaultAction)
        } message: { step in
            Text(confirmationMessage(for: step))
        }
        .onDisappear {
            if !isBusy {
                workflow.reset()
            }
        }
    }

    /// Each step's buttons sit at the top of its card; bring them into view on a new step.
    private func scrollToTop(_ proxy: ScrollViewProxy) {
        withAnimation(.smooth(duration: 0.25)) {
            proxy.scrollTo(Self.topID, anchor: .top)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
                .id(Self.topID)
            folderSection

            if let error = workflow.previewError ?? finalizer.previewError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.callout)
            }

            if workflow.hasProject && workflow.previewError == nil && finalizer.previewError == nil {
                DroneWorkflowStepIndicator(current: workflow.phase)
                    .frame(maxWidth: .infinity)
                phaseCard
                if !workflowFailures.isEmpty {
                    DroneNotesBox(failures: workflowFailures)
                }
            }
        }
        .padding(24)
        .frame(maxWidth: 1_000, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                appState.run(.home)
            } label: {
                Label("Home", systemImage: "house")
            }
            .help("Back to the home screen (⇧⌘H)")
        }

        ToolbarItem(placement: .navigation) {
            Button {
                appState.run(.back)
            } label: {
                Label("Go Back", systemImage: "chevron.backward")
            }
            .help("Go back one step (⌘[ or Esc). Never changes files.")
        }

        if workflow.canUndoFinalizeStep {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    appState.run(.undoFinalizeStep)
                } label: {
                    Label("Undo Last Step", systemImage: "arrow.uturn.backward")
                }
                .help("Revert the last finalize step: restore trashed files and undo renames (⌥⌘Z)")
            }
        }
    }

    private var isBusy: Bool {
        finalizer.isRunning || workflow.compressionSession.isRunning
    }

    private var workflowFailures: [OrganizeFailure] {
        finalizer.failures + workflow.compressionSession.failures
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(AppBranding.droneModeTitle)
                .font(.largeTitle.bold())
            Text(AppBranding.droneModeSubtitle)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var folderSection: some View {
        GlassCard {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Project folder")
                        .font(.headline)
                    if !workflow.hasProject {
                        Text("""
                            Pick the folder that contains your “\(config.rawDirectoryName)” and \
                            “\(config.exportDirectoryName)” subfolders.
                            """)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 12)
                if let path = workflow.projectDirectoryPath {
                    Text(DroneFormat.abbreviatedPath(path))
                        .font(.callout.monospaced())
                        .foregroundStyle(Color.green.opacity(0.9))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Button(workflow.hasProject ? "Change…" : "Choose…") {
                    appState.run(.openFolder)
                }
                .pillActionButton(prominent: !workflow.hasProject)
                .help("Choose the drone project folder (⌘O)")
            }
        }
    }

    @ViewBuilder
    private var phaseCard: some View {
        switch workflow.phase {
        case .validateLayout:
            DroneValidateLayoutStepView(
                result: workflow.validationResult,
                config: config,
                isRunning: false,
                onCreateMissing: { workflow.createMissingOrientationDirectories() },
                action: { workflow.continueFromValidation() }
            )
        case .waitForResolve:
            DroneWaitResolveStepView(
                config: config,
                openResolve: { workflow.openDaVinciResolve() },
                action: { workflow.finishResolveEditing() }
            )
        case .scanExport:
            DroneScanExportStepView(
                exports: workflow.uncompressedExports,
                message: workflow.scanMessage,
                isRunning: false,
                onRescan: { workflow.refreshExportScan() },
                action: { workflow.continueFromScan() }
            )
        case .pickPreset:
            DronePickPresetStepView(
                presets: workflow.presetLoader.presets,
                selectedPreset: workflow.selectedPreset,
                isLoading: workflow.presetLoader.isLoading,
                errorMessage: workflow.presetLoader.errorMessage,
                onSelect: { workflow.selectPreset($0) },
                action: {
                    AppSettings.droneLastHandBrakePreset = workflow.selectedPreset
                    workflow.continueFromPresetPicker()
                }
            )
        case .compress:
            DroneCompressStepView(
                exports: workflow.uncompressedExports,
                preset: workflow.selectedPreset,
                progress: workflow.compressionSession.progress,
                isRunning: workflow.compressionSession.isRunning,
                onStart: { workflow.startCompression() },
                onCancel: { workflow.compressionSession.cancel() },
                action: { workflow.continueFromCompression() }
            )
        case .finalize:
            finalizeStepCard
        case .done:
            DroneDoneStepView(
                projectPath: workflow.projectDirectoryPath,
                config: config,
                onChooseAnother: { appState.run(.openFolder) }
            )
        }
    }

    @ViewBuilder
    private var finalizeStepCard: some View {
        switch finalizer.step {
        case .merge:
            DroneMergeStepView(
                pairs: finalizer.pairMetadata,
                isRunning: finalizer.isRunning,
                statusMessage: finalizer.statusMessage,
                action: { workflow.performFinalizeStep() }
            )
        case .cleanup:
            DroneCleanupStepView(
                plan: finalizer.plan,
                config: config,
                isRunning: finalizer.isRunning,
                statusMessage: finalizer.statusMessage,
                action: { pendingDestructiveStep = .cleanup }
            )
        case .flatten:
            DroneFlattenStepView(
                plan: finalizer.plan,
                config: config,
                isRunning: finalizer.isRunning,
                statusMessage: finalizer.statusMessage,
                action: { pendingDestructiveStep = .flatten }
            )
        case .done:
            DroneDoneStepView(
                projectPath: workflow.projectDirectoryPath,
                config: config,
                onChooseAnother: { appState.run(.openFolder) }
            )
        }
    }

    private func confirmationMessage(for step: DroneFinalizeStep) -> String {
        let plan = finalizer.plan
        switch step {
        case .cleanup:
            let count = plan?.matchedPairs.count ?? 0
            return "\(count) original\(count == 1 ? "" : "s") will be moved to the Trash and compressed files renamed. "
                + "You can undo this step afterwards."
        case .flatten:
            let rawNote = finalizer.config.keepRawAfterFinalize
                ? ""
                : " The “\(finalizer.config.rawDirectoryName)/” folder with the raw footage will be moved to the Trash."
            return "Finished media will be moved into the project folder.\(rawNote) You can undo this step afterwards."
        case .merge, .done:
            return ""
        }
    }
}
