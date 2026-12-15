import AppKit
import SwiftUI

/// Organize Drone Footage: one screen per step, from checking the project's folders to the delivery files.
struct DroneScreen: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openSettings) private var openSettings
    var workflow: DroneWorkflowCoordinator
    @State private var confirmation: Confirmation?

    private var finalizer: DroneFinalizer { workflow.finalizer }
    private var session: HandBrakeCompressionSession { workflow.compressionSession }

    var body: some View {
        content
            .toolbar {
                BackToolbarItem(help: "Back one step (⌘[ or Esc). Never changes files.")
                ToolbarSpacer(.flexible)
                if workflow.hasProject {
                    buttons
                }
            }
            .confirmation($confirmation)
    }

    @ViewBuilder
    private var content: some View {
        if let path = workflow.projectDirectoryPath {
            ScreenColumn(step: [workflow.phase.rawValue, finalizer.step.rawValue]) {
                step(path: path)
                if let error = workflow.phase == .validateLayout
                    ? nil : workflow.previewError ?? finalizer.previewError {
                    RowGroup("1 issue") { IssueRow(path: "", message: error) }
                }
                DroneIssues(failures: issues)
            }
        } else {
            let config = AppSettings.droneFinalizeConfig
            EmptyScreen(
                .drone, title: "Choose a drone project",
                message: "Pick the folder that contains your “\(config.rawDirectoryName)” and "
                    + "“\(config.exportDirectoryName)” subfolders."
            ) {
                Button("Choose…") { appState.run(.openFolder) }
                    .prominentGlass()
                    .keyboardShortcut(.defaultAction)
                    .help("Choose the project folder (↩ or ⌘O)")
            }
        }
    }

    private var issues: [OrganizeFailure] {
        switch workflow.phase {
        case .compress, .finalize, .done: finalizer.failures + session.failures
        default: []
        }
    }

    @ViewBuilder
    private func step(path: String) -> some View {
        let changeFolder = { appState.run(.openFolder) }
        let changeSettings = { appState.showSettings(.drone) { openSettings() } }
        switch workflow.phase {
        case .validateLayout:
            DroneLayoutStep(workflow: workflow, path: path, changeFolder: changeFolder)
        case .waitForResolve:
            DroneResolveStep(
                config: workflow.config, path: path, resolveIsMissing: workflow.resolveIsMissing,
                changeFolder: changeFolder, locateResolve: changeSettings
            )
        case .scanExport:
            DroneScanStep(exports: workflow.uncompressedExports, path: path, changeFolder: changeFolder)
        case .pickPreset:
            DronePresetStep(
                workflow: workflow, path: path, changeFolder: changeFolder, changeSettings: changeSettings
            )
        case .compress:
            DroneCompressStep(workflow: workflow, path: path)
        case .finalize, .done:
            DroneFinalizeSteps(
                finalizer: finalizer, path: path, changeFolder: changeFolder, changeSettings: changeSettings
            )
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var buttons: some ToolbarContent {
        switch workflow.phase {
        case .validateLayout:
            PrimaryToolbarItem(
                "Continue", help: "Continue to editing",
                isDisabled: workflow.validationResult?.canContinue != true, action: workflow.continueFromValidation
            )
        case .waitForResolve:
            SecondaryToolbarItem(
                "Open DaVinci Resolve", help: "Open the app to cut, grade and export",
                action: workflow.openDaVinciResolve
            )
            PrimaryToolbarItem(
                "Done Exporting", help: "Scan the export folder", action: workflow.finishResolveEditing
            )
        case .scanExport:
            SecondaryToolbarItem("Rescan", help: "Look for exports again (⌘R)") { appState.run(.refresh) }
            PrimaryToolbarItem("Continue", help: "Continue to the next step", action: workflow.continueFromScan)
        case .pickPreset:
            PrimaryToolbarItem(
                "Continue", help: "Compress every export with this preset",
                isDisabled: workflow.selectedPreset.isEmpty || workflow.uncompressedExports.isEmpty,
                action: workflow.continueFromPresetPicker
            )
        case .compress:
            if session.isRunning {
                SecondaryToolbarItem("Cancel", help: "Stop and discard the unfinished file", action: session.cancel)
            } else {
                if !session.failures.isEmpty {
                    SecondaryToolbarItem("Try Again", help: "Compress the exports that failed") {
                        workflow.refreshExportScan()
                        workflow.startCompression()
                    }
                }
                PrimaryToolbarItem(
                    "Continue", help: "Continue to merging dates", action: workflow.continueFromCompression
                )
            }
        case .finalize, .done:
            finalizeButtons
        }
    }

    @ToolbarContentBuilder
    private var finalizeButtons: some ToolbarContent {
        if workflow.canUndoFinalizeStep {
            SecondaryToolbarItem(
                "Undo Last Step", symbol: "arrow.uturn.backward",
                help: "Restore trashed files and undo renames of the last step (⌥⌘Z)"
            ) { appState.run(.undoFinalizeStep) }
        }
        switch finalizer.step {
        case .merge:
            PrimaryToolbarItem(
                finalizer.pairMetadata.isEmpty ? "Continue" : "Merge",
                help: "Copy the dates onto the compressed files", isDisabled: isBlocked,
                action: workflow.performFinalizeStep
            )
        case .cleanup:
            let count = cleanupCount
            if count == 0 {
                PrimaryToolbarItem(
                    "Continue", help: "Continue to flattening", isDisabled: isBlocked,
                    action: workflow.performFinalizeStep
                )
            } else {
                PrimaryToolbarItem(
                    "Clean Up \(AppText.count(count, "File"))…", help: "Trash the originals and rename the copies",
                    isDestructive: true, isDisabled: isBlocked, action: confirmCleanup
                )
            }
        case .flatten:
            PrimaryToolbarItem(
                "Flatten Folders…", help: "Move the finished files into the project folder", isDestructive: true,
                isDisabled: isBlocked, action: confirmFlatten
            )
        case .done:
            SecondaryToolbarItem("Reveal in Finder", help: "Reveal the project folder (⇧⌘R)") {
                appState.run(.reveal)
            }
            PrimaryToolbarItem("Choose Another Folder…", help: "Choose another project folder") {
                appState.run(.openFolder)
            }
        }
    }

    private var isBlocked: Bool { finalizer.isRunning || finalizer.plan == nil }

    private var cleanupCount: Int {
        (finalizer.plan?.matchedPairs.count ?? 0) + (finalizer.plan?.unmatchedCompressed.count ?? 0)
    }

    // MARK: Confirmations

    private func confirmCleanup() {
        let originals = finalizer.plan?.matchedPairs.count ?? 0
        confirmation = Confirmation(
            title: "Clean up \(AppText.count(cleanupCount, "file"))?",
            message: (originals == 0
                ? "The compressed files will be renamed."
                : "\(AppText.count(originals, "original")) will be moved to the Trash "
                    + "and the compressed files renamed.")
                + " You can undo this step afterwards.",
            action: "Clean Up", isDestructive: true, perform: workflow.performFinalizeStep
        )
    }

    private func confirmFlatten() {
        let config = finalizer.config
        let raw = config.keepRawAfterFinalize
            ? ""
            : " The “\(config.rawDirectoryName)” folder with the raw footage will be moved to the Trash."
        confirmation = Confirmation(
            title: "Flatten folders?",
            message: "Finished files will be moved into the project folder.\(raw) You can undo this step afterwards.",
            action: "Flatten", isDestructive: true, perform: workflow.performFinalizeStep
        )
    }
}

/// Files the last run could not handle.
private struct DroneIssues: View {
    let failures: [OrganizeFailure]

    var body: some View {
        if !failures.isEmpty {
            RowGroup(AppText.count(failures.count, "issue")) {
                ForEach(failures) { failure in
                    IssueRow(path: failure.filename, message: failure.message)
                }
            }
        }
    }
}
