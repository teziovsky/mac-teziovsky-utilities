import AppKit
import SwiftUI

/// Organize Local Media: choose a folder, then one screen per step. Every change is previewed and
/// confirmed first; while work runs the step's screen gives way to its progress.
struct LocalMediaScreen: View {
    @Environment(AppState.self) private var appState
    var service: LocalPhotosService
    @State private var filter = ""
    @State private var confirmation: Confirmation?

    var body: some View {
        content
            .toolbar {
                BackToolbarItem()
                ToolbarSpacer(.flexible)
                if service.isRunning {
                    cancelButton
                } else if service.directory != nil {
                    if service.lastScanCompleted {
                        stepButtons
                    } else {
                        PrimaryToolbarItem("Rescan", help: "Scan the folder again") { appState.run(.refresh) }
                    }
                }
            }
            .confirmation($confirmation)
            .onChange(of: service.workflowStep) { filter = "" }
            .onChange(of: service.directory) { filter = "" }
    }

    @ViewBuilder
    private var content: some View {
        if let directory = service.directory {
            ScreenColumn(step: [service.workflowStep.rawValue, service.isRunning ? 1 : 0]) {
                if service.isRunning {
                    LocalMediaProgress(service: service, directory: directory)
                } else if !service.lastScanCompleted {
                    StepHeader("The scan did not finish", "Nothing changed. Scan again to see the previews.")
                    RowGroup { FolderRow(path: directory.path) { appState.run(.openFolder) } }
                } else {
                    step(directory)
                }
                if !service.isRunning {
                    LocalMediaIssues(failures: service.failures, directory: directory)
                }
            }
        } else {
            EmptyScreen(
                .folder, title: "Choose a media folder",
                message: "It is scanned with all its subfolders. Every change is previewed before anything moves."
            ) {
                Button("Choose & Scan…") { appState.run(.openFolder) }
                    .prominentGlass()
                    .keyboardShortcut(.defaultAction)
                    .help("Choose a media folder and scan it (↩ or ⌘O)")
            }
        }
    }

    @ViewBuilder
    private func step(_ directory: URL) -> some View {
        switch service.workflowStep {
        case .convert:
            LocalMediaConvertStep(service: service, directory: directory, filter: filter) {
                appState.run(.openFolder)
            } replace: {
                confirmReplacement()
            }
        case .repair:
            LocalMediaRepairStep(service: service, filter: filter)
        case .organize:
            LocalMediaOrganizeStep(service: service, filter: filter)
        case .complete:
            LocalMediaSummaryStep(service: service)
        }
    }

    // MARK: Toolbar

    private var cancelButton: some ToolbarContent {
        // The run ends after the current file; until then the button says so.
        let isCancelling = service.cancellationMessage != nil
        return SecondaryToolbarItem(
            isCancelling ? "Cancelling…" : "Cancel", help: "Stop after the current file", isDisabled: isCancelling
        ) { service.cancel() }
    }

    @ToolbarContentBuilder
    private var stepButtons: some ToolbarContent {
        switch service.workflowStep {
        case .convert:
            if service.conversionItems.isEmpty {
                continueButton(to: .repair)
            } else {
                FilterToolbarItem(text: $filter)
                SecondaryToolbarItem("Skip", help: "Continue without converting") { service.workflowStep = .repair }
                let count = service.includedConversionItems.count
                PrimaryToolbarItem(
                    "Convert \(AppText.count(count, "File"))…", help: "Convert the files in this preview",
                    isDisabled: count == 0, action: confirmConversion
                )
            }
        case .repair:
            if service.currentChunk.isEmpty {
                if !service.items.isEmpty { FilterToolbarItem(text: $filter) }
                continueButton(to: .organize)
            } else {
                FilterToolbarItem(text: $filter)
                SecondaryToolbarItem("Skip", help: "Continue without fixing dates") {
                    service.workflowStep = .organize
                }
                PrimaryToolbarItem(
                    "Fix \(AppText.count(service.currentChunk.count, "Date"))…",
                    help: "Fix the dates in this preview", action: confirmRepair
                )
            }
        case .organize:
            if service.organizationItems.isEmpty {
                continueButton(to: .complete)
            } else {
                FilterToolbarItem(text: $filter)
                let count = service.includedOrganizationItems.count
                PrimaryToolbarItem(
                    "Organize \(AppText.count(count, "File"))…",
                    help: "Move every file as shown in this preview", isDisabled: count == 0,
                    action: confirmOrganization
                )
            }
        case .complete:
            SecondaryToolbarItem("Rescan", help: "Scan the folder again (⌘R)") { appState.run(.refresh) }
            PrimaryToolbarItem("Done", help: "Back to the home screen") { appState.run(.home) }
        }
    }

    private func continueButton(to step: LocalPhotosWorkflowStep) -> some ToolbarContent {
        PrimaryToolbarItem("Continue", help: "Continue to \(step.title)") { service.workflowStep = step }
    }

    // MARK: Confirmations

    private func confirmConversion() {
        let items = service.includedConversionItems
        let keepsOriginals = items.allSatisfy(\.keepOriginal)
        confirmation = Confirmation(
            title: "Convert \(AppText.count(items.count, "file"))?",
            message: "Files convert exactly as shown in the preview. " + (keepsOriginals
                ? "Every original is kept."
                : "Each original goes to the Trash only after its converted copy fully decodes and is complete."),
            action: "Convert", perform: service.convertAll
        )
    }

    private func confirmReplacement() {
        let count = service.includedReplaceablePairs.count
        confirmation = Confirmation(
            title: "Replace \(AppText.count(count, "original"))?",
            message: "The originals go to the Trash. Each copy is checked again first, "
                + "and copies take the original’s name.",
            action: "Replace", isDestructive: true, perform: service.replaceOriginals
        )
    }

    private func confirmRepair() {
        confirmation = Confirmation(
            title: "Fix \(AppText.count(service.currentChunk.count, "date"))?",
            message: "Finder dates and the dates stored in each file change exactly as shown in the preview. "
                + "This can’t be undone.",
            action: "Fix Dates", perform: service.repairCurrentChunk
        )
    }

    private func confirmOrganization() {
        confirmation = Confirmation(
            title: "Organize \(AppText.count(service.includedOrganizationItems.count, "file"))?",
            message: "Every file moves exactly as shown in the preview.",
            action: "Organize", perform: service.organizeAll
        )
    }
}

/// What a running scan, conversion, repair, move or replacement shows.
private struct LocalMediaProgress: View {
    var service: LocalPhotosService
    let directory: URL

    var body: some View {
        StepHeader(title, subtitle)
        RowGroup { FolderRow(path: directory.path) }
        ProgressGroup(
            title: "\(AppText.number(progress.processed)) of \(AppText.count(progress.total, "file"))",
            fraction: progress.fraction, detail: progress.currentPath
        )
    }

    private var progress: FileDateRepairProgress {
        if service.isConverting { return service.conversionProgress }
        if service.isOrganizing { return service.organizationProgress }
        if service.isReplacing { return service.replacementProgress }
        return service.progress
    }

    private var title: String {
        service.isScanning ? "Scanning media" : service.activityTitle ?? ""
    }

    private var subtitle: String {
        if service.isScanning { return "Nothing changes during the scan." }
        let done = if service.isConverting {
            "converted are kept"
        } else if service.isRepairing {
            "fixed keep their new dates"
        } else if service.isReplacing {
            "replaced stay replaced"
        } else {
            "moved stay in their year folders"
        }
        return "You can cancel at any time. Files already \(done)."
    }
}

/// Files the last scan or run could not handle.
private struct LocalMediaIssues: View {
    private static let limit = 50
    let failures: [FileDateRepairFailure]
    let directory: URL

    var body: some View {
        if !failures.isEmpty {
            RowGroup(AppText.count(failures.count, "issue")) {
                ForEach(failures.prefix(Self.limit)) { failure in
                    IssueRow(path: failure.relativePath, message: failure.message) {
                        ExternalDriveReveal.file(failure.relativePath, source: directory)
                    }
                }
                if failures.count > Self.limit {
                    GroupRow("And \(AppText.number(failures.count - Self.limit)) more")
                }
            }
        }
    }
}
