import SwiftUI

/// Convert media: the preview, and copies an earlier run made that can now replace their originals.
struct LocalMediaConvertStep: View {
    var service: LocalPhotosService
    let directory: URL
    let filter: String
    let changeFolder: () -> Void
    let replace: () -> Void

    var body: some View {
        StepHeader("Convert media", LocalMediaText.convertSubtitle(
            count: service.conversionItems.count, summary: service.conversionSummary
        ))
        RowGroup { FolderRow(path: directory.path, change: changeFolder) }
        LocalMediaNote(text: service.cancellationMessage)
        if !service.conversionItems.isEmpty {
            LocalMediaTreeGroup(
                title: "Preview", service: service, items: service.conversionItems,
                path: \.sourceRelativePath, filter: filter, step: .conversion
            ) { item, depth in
                LocalMediaFileRow(
                    service: service, path: item.sourceRelativePath, fileURL: item.sourceURL, step: .conversion,
                    isVideo: item.kind.isVideo, depth: depth,
                    detail: Text(LocalMediaText.conversionDetail(
                        destination: item.destinationRelativePath, keepsOriginal: item.keepOriginal,
                        renamed: item.destinationWasRenamed
                    ))
                )
            }
        }
        replacements
    }

    @ViewBuilder
    private var replacements: some View {
        if let summary = service.replacementSummary {
            LocalMediaNote(
                text: LocalMediaText.replacementSummary(summary),
                isWarning: summary.failed + summary.keptCopyName + summary.cancelled > 0
            )
            if !summary.issues.isEmpty {
                RowGroup(AppText.count(summary.issues.count, "issue")) {
                    ForEach(summary.issues) { issue in
                        IssueRow(path: issue.relativePath, message: issue.message) {
                            ExternalDriveReveal.file(issue.relativePath, source: directory)
                        }
                    }
                }
            }
        }
        if !service.replaceablePairs.isEmpty {
            LocalMediaTreeGroup(
                title: "Copies ready to replace originals", service: service, items: service.replaceablePairs,
                path: \.originalRelativePath, filter: filter, step: .replacement
            ) { pair, depth in
                LocalMediaFileRow(
                    service: service, path: pair.originalRelativePath, fileURL: pair.originalURL, step: .replacement,
                    isVideo: pair.isVideo, depth: depth, detail: Text(LocalMediaText.replacementDetail(pair))
                )
            } accessory: {
                let count = service.includedReplaceablePairs.count
                Button("Replace \(AppText.count(count, "Original"))…", action: replace)
                    .buttonStyle(.small)
                    .disabled(count == 0)
                    .help("Move the ticked originals to the Trash and give their copies the original names")
            }
        }
    }
}

/// Repair dates: what each file's date is and will be, and how many to fix in one go.
struct LocalMediaRepairStep: View {
    @Bindable var service: LocalPhotosService
    let filter: String

    var body: some View {
        StepHeader("Repair dates", LocalMediaText.repairSubtitle(
            scanned: service.scannedFileCount, wrong: service.items.count,
            repaired: service.repairedIDs.count, remaining: service.pendingItems.count
        ))
        LocalMediaNote(text: service.cancellationMessage)
        if !service.items.isEmpty {
            RowGroup {
                GroupRow("Fix at once", subtitle: "Work in smaller chunks if you want to check the result as you go") {
                    ValueMenu(
                        label: "Fix at once", selection: $service.chunkSize, options: LocalMediaText.chunkSizes,
                        title: LocalMediaText.chunkTitle
                    )
                }
            }
            LocalMediaTreeGroup(
                title: "Preview", service: service, items: service.items, path: \.relativePath, filter: filter,
                step: .repair
            ) { item, depth in
                LocalMediaRepairRow(service: service, item: item, depth: depth)
            } accessory: {
                if !service.repairedIDs.isEmpty {
                    Button("Clear Repaired", action: service.clearProcessed)
                        .buttonStyle(.small)
                        .help("Remove the files that are already fixed from the list")
                }
            }
        }
    }
}

private struct LocalMediaRepairRow: View {
    var service: LocalPhotosService
    let item: FileDateRepairItem
    let depth: Int
    @State private var isExpanded = false

    var body: some View {
        let isRepaired = service.repairedIDs.contains(item.id)
        let failure = !isRepaired && service.attemptedIDs.contains(item.id) ? service.failureMessage(for: item.id) : nil
        VStack(spacing: 0) {
            LocalMediaFileRow(
                service: service, path: item.relativePath, fileURL: item.fileURL, step: .repair,
                isVideo: MediaFileClassifier.isVideo(item.relativePath), depth: depth, detail: detail(failure),
                outcome: isRepaired ? .done : failure == nil ? nil : .failed
            ) {
                Button {
                    isExpanded.toggle()
                } label: {
                    RowChevron(isExpanded: isExpanded)
                        .padding(6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(-6)
                .help(isExpanded ? "Hide the dates found in this file" : "Show every date found in this file")
                .accessibilityLabel(isExpanded ? "Hide dates" : "Show dates")
            }
            .onTapGesture { isExpanded.toggle() }
            if isExpanded {
                evidence
            }
        }
    }

    private func detail(_ failure: String?) -> Text {
        if let failure { return Text(failure) }
        let change = AppDateText.change(from: item.newestDisagreeingDate, to: item.proposedDate)
        return Text("""
            \(Text(change.old).strikethrough()) to \(Text(change.new).foregroundStyle(Palette.green)), \
            from \(LocalMediaText.source(item.proposedSource))
            """)
    }

    private var evidence: some View {
        VStack(spacing: 4) {
            ForEach(item.evidence) { evidence in
                HStack {
                    Text(evidence.source.label)
                    Spacer()
                    Text(AppDateText.dateTime(evidence.date))
                        .monospacedDigit()
                }
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(Palette.secondary)
        .padding(.leading, 69 + LocalMediaFileRow<EmptyView>.indent * CGFloat(depth))
        .padding(.trailing, 14)
        .padding(.bottom, 10)
    }
}

/// Organize files: where each file goes, and the ones that stay in their year folder.
struct LocalMediaOrganizeStep: View {
    var service: LocalPhotosService
    let filter: String

    var body: some View {
        StepHeader("Organize files", LocalMediaText.organizeSubtitle(
            moves: service.organizationItems.count, scanned: service.scannedFileCount,
            alreadyOrganized: service.organizationSkippedCount
        ))
        LocalMediaNote(text: service.cancellationMessage)
        if !service.organizationItems.isEmpty {
            LocalMediaTreeGroup(
                title: "Preview", service: service, items: service.organizationItems,
                path: \.sourceRelativePath, filter: filter, step: .organization
            ) { item, depth in
                LocalMediaFileRow(
                    service: service, path: item.sourceRelativePath, fileURL: item.sourceURL, step: .organization,
                    isVideo: item.isVideo, depth: depth,
                    detail: Text(LocalMediaText.organizationDetail(
                        destination: item.destinationRelativePath, date: item.proposedDate,
                        source: item.proposedSource, renamed: item.destinationWasRenamed
                    ))
                )
            }
        }
        if !service.keptItems.isEmpty {
            LocalMediaKeptGroup(items: service.keptItems)
        }
    }
}

/// Files that stay in their year folder because only file-system dates disagree.
private struct LocalMediaKeptGroup: View {
    let items: [LocalMediaKeptItem]
    @State private var isExpanded = false
    @State private var showsAll = false

    var body: some View {
        let limit = LocalMediaListLimit.files
        let visible = showsAll ? items : Array(items.prefix(limit))
        VStack(spacing: 0) {
            LazyRowGroup(items: [Row.header] + (isExpanded ? visible.map(Row.item) : [])) { row in
                switch row {
                case .header: header
                case .item(let item): itemRow(item)
                }
            } trailer: {
                if isExpanded, items.count > visible.count {
                    ShowAllRow(count: items.count) { showsAll = true }
                }
            } accessory: {
                EmptyView()
            }
        }
    }

    private enum Row: Identifiable {
        case header
        case item(LocalMediaKeptItem)

        var id: String {
            switch self {
            case .header: "header"
            case .item(let item): "item:" + item.id
            }
        }
    }

    private var header: some View {
        Button {
            isExpanded.toggle()
        } label: {
            GroupRow(
                items.count == 1
                    ? "1 file stays in its year folder"
                    : "\(AppText.number(items.count)) files stay in their year folder",
                subtitle: "Only their file-system date disagrees", minHeight: 50
            ) {
                RowIcon(.folder, color: Palette.secondary)
            } trailing: {
                RowChevron(isExpanded: isExpanded)
            }
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
    }

    private func itemRow(_ item: LocalMediaKeptItem) -> some View {
        GroupRow(
            item.relativePath,
            subtitle: "Stays in \(item.yearFolder), \(AppDateText.day(item.disagreeingDate)) "
                + "from \(LocalMediaText.source(item.disagreeingSource))",
            minHeight: 48, indent: 29
        ) {
            EmptyView()
        } trailing: {
            EmptyView()
        }
        .contextMenu { RevealButton(url: item.fileURL) }
    }
}

/// Summary: what moved, what is left, and the next workflow for these files.
struct LocalMediaSummaryStep: View {
    @Environment(AppState.self) private var appState
    var service: LocalPhotosService

    var body: some View {
        let header = LocalMediaText.summaryHeader(service.organizationSummary)
        StepHeader(header.title, header.subtitle)
        RowGroup("Organized") {
            if let summary = service.organizationSummary {
                GroupRow("Moved") { RowValue(AppText.number(summary.moved)) }
                GroupRow("Skipped") { RowValue(AppText.number(skipped)) }
                GroupRow("Failed") { RowValue(AppText.number(summary.failed)) }
            } else {
                GroupRow("Already organized") { RowValue(AppText.number(service.organizationSkippedCount)) }
            }
            GroupRow("Moves remaining in the new preview") {
                RowValue(AppText.number(service.organizationItems.count))
                if !service.organizationItems.isEmpty {
                    Button("Review…") { service.workflowStep = .organize }
                        .buttonStyle(.small)
                }
            }
        }
        RowGroup("Next") {
            Button(action: appState.moveOrganizedFolderToDrive) {
                GroupRow(
                    "Move these files to the archive drive", subtitle: "Opens Move to External Drive", minHeight: 56
                ) {
                    RouteTile(route: .externalDrive, size: 30)
                } trailing: {
                    RowChevron()
                }
            }
            .buttonStyle(RowButtonStyle())
        }
    }

    /// The files left out by hand; they are still in the new preview.
    private var skipped: Int {
        service.organizationItems.count - service.includedOrganizationItems.count
    }
}

/// One line about the last run, such as a cancellation.
private struct LocalMediaNote: View {
    let text: String?
    var isWarning = true

    var body: some View {
        if let text {
            RowGroup {
                GroupRow(Text(text).foregroundStyle(Palette.secondary)) {
                    RowIcon(
                        isWarning ? .warning : .checkmark,
                        color: isWarning ? Palette.orange : Palette.green
                    )
                } trailing: {
                    EmptyView()
                }
            }
        }
    }
}
