import SwiftUI

/// Move to External Drive: check both folders and review, move, then a summary of the run.
struct ExternalDriveScreen: View {
    @Environment(AppState.self) private var appState
    var service: ExternalDriveTransferService
    @State private var confirmation: Confirmation?

    private enum Phase {
        case notChosen
        case notConnected
        case checking
        case failed(String)
        case incomplete
        case reviewed(ExternalDriveReview)
    }

    private var phase: Phase {
        if service.sourceURL == nil || service.preflightState == .notChosen { return .notChosen }
        if case .notConnected = service.preflightState { return .notConnected }
        if service.isChecking { return .checking }
        if let failure = service.checkFailure { return .failed(failure) }
        return service.review.map(Phase.reviewed) ?? .incomplete
    }

    private var name: String { service.destinationName }

    var body: some View {
        ScreenColumn(step: service.step) {
            switch service.step {
            case .review: review
            case .moving: ExternalDriveMoving(service: service)
            case .summary: ExternalDriveSummary(service: service)
            }
        }
        .toolbar {
            BackToolbarItem()
            ToolbarSpacer(.flexible)
            switch service.step {
            case .review: reviewButtons
            case .moving:
                SecondaryToolbarItem(
                    "Cancel", help: "Stop now. The file being copied is rolled back; files already moved stay moved."
                ) { service.cancel() }
            case .summary:
                SecondaryToolbarItem("Show Log", help: "Reveal the log of every file in Finder") {
                    appState.showExternalDriveLog()
                }
                PrimaryToolbarItem("Done", help: "Back to the home screen") { appState.run(.home) }
            }
        }
        .confirmation($confirmation)
    }

    // MARK: Review

    @ViewBuilder
    private var review: some View {
        switch phase {
        case .notChosen:
            StepHeader(AppRoute.externalDrive.title,
                       "Check organized photos and videos, then move them to your archive drive.")
            RowGroup(
                "Folders",
                footer: "Files keep their relative path: 2024/IMG_0001.jpg goes to the same place on the drive."
            ) { folderRows }
        case .notConnected:
            StepHeader("\(name) is not connected", "Connect the drive, then check again. Nothing has changed.")
            RowGroup { folderRows }
        case .checking:
            StepHeader("Checking files", "Nothing changes during the check.")
            RowGroup { folderRows }
            ProgressGroup(
                title: "\(AppText.number(service.checkProgress.processed)) of "
                    + AppText.count(service.checkProgress.total, "file"),
                fraction: service.checkProgress.fraction, detail: service.checkProgress.currentPath
            )
        case let .failed(message):
            StepHeader("The source folder could not be checked", message)
            RowGroup { folderRows }
        case .incomplete:
            StepHeader("The check did not finish", "Nothing has changed. Check again to see what can move.")
            RowGroup { folderRows }
        case let .reviewed(review):
            StepHeader("Review", ExternalDriveText.reviewSubtitle(
                review, toMove: AppText.size(review.readyByteCount), free: freeSpace, destinationName: name
            ))
            RowGroup { folderRows }
            if !review.entries.isEmpty {
                ExternalDriveBuckets(
                    title: "Files", review: review,
                    buckets: [.ready, .needsOrganizing, .alreadyOnDestination, .notMedia, .problem],
                    sourceURL: service.sourceURL, destinationName: name, trashOriginals: confirmTrash
                )
            }
        }
    }

    private var freeSpace: String? {
        guard case let .ready(freeBytes) = service.preflightState else { return nil }
        return AppText.size(freeBytes)
    }

    @ViewBuilder
    private var folderRows: some View {
        folderRow("From", path: service.sourceURL?.path, role: .source)
        folderRow("To", path: service.destination.path, role: .destination)
    }

    private func folderRow(_ title: String, path: String?, role: ExternalDriveFolderRole) -> some View {
        let isMissing = if role == .destination, case .notConnected = service.preflightState { true } else { false }
        return GroupRow(title) {
            if let path, isMissing {
                StatusLabel(AppText.path(path), glyph: .warning, color: Palette.orange)
            } else {
                RowValue(path.map(AppText.path) ?? "Not chosen")
                    .truncationMode(.middle)
                    .frame(maxWidth: 360, alignment: .trailing)
            }
            if !service.isChecking {
                Button(path == nil ? "Choose…" : "Change…") { appState.chooseExternalDriveFolder(role) }
                    .buttonStyle(.small)
                    .help(role == .source ? "Choose the folder to move from" : "Choose the folder on the drive")
            }
        }
        .help(path ?? "")
    }

    @ToolbarContentBuilder
    private var reviewButtons: some ToolbarContent {
        switch phase {
        case .notChosen:
            if service.sourceURL == nil {
                PrimaryToolbarItem("Choose Source Folder…", help: "Choose the folder to move from") {
                    appState.chooseExternalDriveFolder(.source)
                }
            } else {
                PrimaryToolbarItem("Choose Drive Folder…", help: "Choose the folder on the drive") {
                    appState.chooseExternalDriveFolder(.destination)
                }
            }
        case .checking:
            SecondaryToolbarItem("Cancel", help: "Stop checking. Nothing has changed.") { service.cancel() }
        case .notConnected, .failed, .incomplete:
            checkAgainButton
        case let .reviewed(review):
            if review.readyUnits.isEmpty {
                checkAgainButton
            } else {
                SecondaryToolbarItem(
                    "Check Again", symbol: "arrow.clockwise", help: "Check the folder and the drive again (⌘R)"
                ) { appState.run(.refresh) }
                PrimaryToolbarItem(
                    "Move \(AppText.count(review.entries(in: .ready).count, "File")) to \(name)…",
                    help: "Move the ready files"
                ) { pressMove(review) }
            }
        }
    }

    private var checkAgainButton: some ToolbarContent {
        PrimaryToolbarItem("Check Again", help: "Check the source folder and the drive again") {
            appState.run(.refresh)
        }
    }

    // MARK: Runs

    private func pressMove(_ review: ExternalDriveReview) {
        switch moveAction(review) {
        case .checkAgain: appState.run(.refresh)
        case let .notice(message): appState.showNotice(message)
        case let .confirm(fileCount):
            confirmation = Confirmation(
                title: "Move \(AppText.count(fileCount, "file")) to \(name)?",
                message: ExternalDriveText.moveConfirmationMessage(review, destinationName: name),
                action: "Move"
            ) {
                service.moveReady()
                explainIfNotStarted(checksSpace: true)
            }
        }
    }

    private func confirmTrash() {
        let count = service.review?.entries(in: .alreadyOnDestination).count ?? 0
        confirmation = Confirmation(
            title: "Move \(AppText.count(count, "original")) to the Trash?",
            message: "Each original goes to the Trash only if it is identical to the copy already on \(name). "
                + "Different files stay where they are.",
            action: "Move to Trash", isDestructive: true
        ) {
            service.trashExistingOriginals()
            explainIfNotStarted(checksSpace: false)
        }
    }

    private func moveAction(_ review: ExternalDriveReview) -> ExternalDriveText.MoveAction {
        ExternalDriveText.moveAction(
            review, preflight: service.preflightState, destinationName: name,
            formatBytes: ExternalDriveText.byteCount
        )
    }

    /// The service re-checks the drive before a run starts; when it refuses, say why instead of doing nothing.
    private func explainIfNotStarted(checksSpace: Bool) {
        guard !service.isTransferring else { return }
        if checksSpace, let review = service.review, case let .notice(message) = moveAction(review) {
            appState.showNotice(message)
        } else if case let .notConnected(message) = service.preflightState {
            appState.showNotice(message)
        } else {
            appState.showNotice("The run couldn't start. Press Check Again (⌘R) and try again.")
        }
    }
}

private struct ExternalDriveMoving: View {
    var service: ExternalDriveTransferService

    private var progress: ExternalDriveProgress { service.progress }

    var body: some View {
        StepHeader(service.activityTitle ?? "Moving files", service.isTrashingExisting
            ? "An original goes to the Trash only if it is identical to its copy on the drive."
            : "Each original goes to the Trash only after its copy is checked. "
                + "The Mac stays awake until the run ends.")
        RowGroup {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(ExternalDriveText.movingTitle(progress))
                        .font(.system(size: 22, weight: .bold))
                    Spacer()
                    if let remaining = progress.estimatedRemaining {
                        Text(ExternalDriveText.remaining(remaining))
                            .foregroundStyle(Palette.secondary)
                    }
                }
                .frame(minHeight: 28)
                ProgressView(value: fraction)
                    .progressViewStyle(.bar)
                    .accessibilityLabel("Run progress")
                Text("\(AppText.size(progress.bytesDone)) of \(AppText.size(progress.bytesTotal))")
                    .foregroundStyle(Palette.secondary)
                    .frame(minHeight: 18)
            }
            .font(.system(size: 13))
            .monospacedDigit()
            .padding(.horizontal, 14)
            .padding(.vertical, 16)
            if !progress.currentPath.isEmpty {
                GroupRow(progress.currentPath, subtitle: currentActivity, minHeight: 50) {
                    RowIcon(MediaFileClassifier.isVideo(progress.currentPath) ? .film : .photo)
                } trailing: {
                    RowValue(AppText.size(progress.currentFileBytesTotal))
                }
            }
        }
    }

    private var fraction: Double {
        Double(progress.bytesDone) / Double(max(progress.bytesTotal, 1))
    }

    private var currentActivity: String {
        if service.isTrashingExisting { return "Comparing the original with its copy" }
        return progress.currentFileBytesDone >= progress.currentFileBytesTotal
            ? "Checking the copy against the original"
            : "Copying, \(AppText.size(progress.currentFileBytesDone)) done"
    }
}

private struct ExternalDriveSummary: View {
    var service: ExternalDriveTransferService

    private var name: String { service.destinationName }

    var body: some View {
        if let summary = service.summary {
            StepHeader(
                ExternalDriveText.headline(summary, destinationName: name), ExternalDriveText.summarySubtitle(summary)
            )
            let items = ExternalDriveText.attentionItems(summary, destinationName: name)
            if !items.isEmpty {
                LazyRowGroup("Needs attention", items: items) { item in
                    IssueRow(path: item.relativePath, message: item.message) {
                        ExternalDriveReveal.file(
                            item.relativePath, source: service.sourceURL, destination: service.destination
                        )
                    }
                }
            }
            // The buckets this run didn't touch, so nothing left behind goes unmentioned.
            if let review = service.review {
                ExternalDriveBuckets(
                    title: "Not part of this run", review: review,
                    buckets: summary.kind == .move
                        ? [.needsOrganizing, .alreadyOnDestination, .notMedia, .problem]
                        : [.needsOrganizing, .notMedia, .problem],
                    sourceURL: service.sourceURL, destinationName: name
                )
            }
        }
    }
}
