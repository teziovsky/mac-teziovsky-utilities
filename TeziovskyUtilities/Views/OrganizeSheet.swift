import AppKit
import SwiftUI

/// The progress of organizing one album, then its result.
struct OrganizeSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    private var exporter: OrganizeExporter { appState.organizeExporter }

    var body: some View {
        if exporter.isRunning {
            running
        } else {
            result
        }
    }

    private var running: some View {
        SheetFrame(title: "Organizing \(exporter.sourceAlbumName ?? "album")") {
            RowGroup {
                if let folder = exporter.exportDirectory {
                    GroupRow("Export folder") { RowValue(AppText.path(folder.path)) }
                }
                if let album = exporter.destinationAlbumTitle {
                    GroupRow("Moves to album") { RowValue(album) }
                }
            }
            if let progress = exporter.progress {
                VStack(alignment: .leading, spacing: 7) {
                    ProgressView(value: progress.fraction)
                        .progressViewStyle(.bar)
                        .accessibilityLabel("Items organized")
                    HStack {
                        Text("\(AppText.number(progress.current)) of \(AppText.number(progress.total))")
                            .monospacedDigit()
                        Spacer()
                        if let remaining = remaining(progress) {
                            Text(remaining)
                                .foregroundStyle(Palette.secondary)
                        }
                    }
                    .frame(minHeight: 18)
                    Text(progress.filename.isEmpty ? " " : progress.filename)
                        .foregroundStyle(Palette.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(minHeight: 18)
                }
            }
        } buttons: {
            Button("Cancel", action: exporter.cancel)
                .plainGlass()
                .keyboardShortcut(.cancelAction)
        }
        .interactiveDismissDisabled()
    }

    private func remaining(_ progress: OrganizeProgress) -> String? {
        guard let startedAt = exporter.startedAt else { return nil }
        return OrganizeETA.remaining(
            processed: progress.current, total: progress.total, elapsed: Date().timeIntervalSince(startedAt)
        ).map(OrganizeETA.text)
    }

    // MARK: Result

    private var result: some View {
        SheetFrame(title: resultTitle) {
            Text(resultMessage)
                .lineSpacing(2)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !exporter.failures.isEmpty {
                ScrollView {
                    OrganizeIssues(failures: exporter.failures)
                }
                .scrollBounceBehavior(.basedOnSize)
                .fixedSize(horizontal: false, vertical: exporter.failures.count <= 5)
                .frame(maxHeight: 290)
            }
        } buttons: {
            if let folder = exporter.exportDirectory, exporter.progress?.movedCount ?? 0 > 0 {
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                    .plainGlass()
            }
            Button("Done") { dismiss() }
                .prominentGlass()
                .keyboardShortcut(.defaultAction)
                .escapeKey { dismiss() }
        }
    }

    private var resultTitle: String {
        guard let progress = exporter.progress else { return "Nothing organized" }
        return "Organized \(AppText.number(progress.movedCount)) of \(AppText.number(progress.total))"
    }

    private var resultMessage: String {
        guard let progress = exporter.progress else { return "" }
        if progress.wasCancelled {
            return "Cancelled. Some items may already be exported or moved."
        }
        guard exporter.failures.isEmpty, progress.failedCount == 0, progress.skippedCount == 0 else {
            return "Exported files stay on disk even when a move failed. Run Organize again for the remaining items."
        }
        return "Every item is exported and moved to “\(exporter.destinationAlbumTitle ?? "")”."
    }
}

private struct OrganizeIssues: View {
    private static let limit = 50
    let failures: [OrganizeFailure]

    var body: some View {
        RowGroup(AppText.count(failures.count, "issue")) {
            ForEach(failures.prefix(Self.limit)) { failure in
                IssueRow(path: failure.filename, message: failure.message)
            }
            if failures.count > Self.limit {
                GroupRow("And \(AppText.number(failures.count - Self.limit)) more")
            }
        }
    }
}
