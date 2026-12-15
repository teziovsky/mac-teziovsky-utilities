import SwiftUI

/// The checked files in one group: a row per non-empty bucket that opens to list its files.
struct ExternalDriveBuckets: View {
    @Environment(AppState.self) private var appState
    let title: String
    let review: ExternalDriveReview
    let buckets: [ExternalDriveBucket]
    let sourceURL: URL?
    let destinationName: String
    /// nil after a run, when the rows only say what was left out.
    var trashOriginals: (() -> Void)?
    @State private var expanded: Set<ExternalDriveBucket> = [.problem]
    @State private var showsAll: Set<ExternalDriveBucket> = []

    private enum Row: Identifiable {
        case bucket(ExternalDriveBucket, count: Int)
        case file(ExternalDriveBucket, ExternalDriveEntry)
        case showAll(ExternalDriveBucket, count: Int)

        var id: String {
            switch self {
            case let .bucket(bucket, _): "bucket:\(bucket)"
            case let .file(_, entry): "file:" + entry.id
            case let .showAll(bucket, _): "all:\(bucket)"
            }
        }
    }

    private var rows: [Row] {
        buckets.flatMap { bucket -> [Row] in
            let entries = review.entries(in: bucket)
            guard !entries.isEmpty else { return [] }
            guard expanded.contains(bucket) else { return [.bucket(bucket, count: entries.count)] }
            let visible = showsAll.contains(bucket) ? entries[...] : entries.prefix(LocalMediaListLimit.files)
            return [.bucket(bucket, count: entries.count)] + visible.map { .file(bucket, $0) }
                + (visible.count < entries.count ? [.showAll(bucket, count: entries.count)] : [])
        }
    }

    var body: some View {
        let rows = rows
        if !rows.isEmpty {
            LazyRowGroup(title, items: rows) { row in
                switch row {
                case let .bucket(bucket, count): bucketRow(bucket, count: count)
                case let .file(bucket, entry): fileRow(entry, in: bucket)
                case let .showAll(bucket, count): ShowAllRow(count: count) { showsAll.insert(bucket) }
                }
            }
        }
    }

    private func bucketRow(_ bucket: ExternalDriveBucket, count: Int) -> some View {
        let isExpanded = expanded.contains(bucket)
        let isLink = bucket == .needsOrganizing && trashOriginals == nil
        let subtitle = trashOriginals == nil ? nil : bucketSubtitle(bucket)
        return GroupRow(
            bucketTitle(bucket), subtitle: subtitle, minHeight: subtitle == nil ? 44 : 52, truncation: .tail
        ) {
            RowIcon(glyph(bucket), color: color(bucket))
        } trailing: {
            RowValue(AppText.number(count))
            if bucket == .needsOrganizing {
                Button("Open in Local Media", action: appState.openSourceInLocalMedia)
                    .buttonStyle(.small)
                    .help("Fix dates, conversions and folders for the files that need organizing")
            }
            if bucket == .alreadyOnDestination, let trashOriginals {
                Button("Trash Originals…", action: trashOriginals)
                    .buttonStyle(.small)
                    .help("Move the originals whose identical copies are already on \(destinationName) to the Trash")
            }
            // After a run these files are a click away in Local Media, so the row doesn't open.
            if !isLink {
                Button { toggle(bucket) } label: {
                    RowChevron(isExpanded: isExpanded)
                        .padding(6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(-6)
                .accessibilityLabel(isExpanded ? "Hide files" : "Show files")
            }
        }
        .onTapGesture { if !isLink { toggle(bucket) } }
    }

    private func toggle(_ bucket: ExternalDriveBucket) {
        if expanded.remove(bucket) == nil { expanded.insert(bucket) }
    }

    private func fileRow(_ entry: ExternalDriveEntry, in bucket: ExternalDriveBucket) -> some View {
        let detail = [entry.reason, entry.note].compactMap { $0 }.joined(separator: ". ")
        return GroupRow(entry.relativePath, subtitle: detail.isEmpty ? nil : detail, minHeight: 48, indent: 29) {
            EmptyView()
        } trailing: {
            RowValue(AppText.size(entry.byteCount))
            Button("Reveal") { ExternalDriveReveal.file(entry.relativePath, source: sourceURL) }
                .buttonStyle(.small)
                .help("Reveal in Finder")
                .accessibilityLabel("Reveal \(entry.relativePath) in Finder")
        }
    }

    private func bucketTitle(_ bucket: ExternalDriveBucket) -> String {
        switch bucket {
        case .ready: "Ready to move"
        case .needsOrganizing: "Need organizing"
        case .alreadyOnDestination: "Already on \(destinationName)"
        case .notMedia: "Not media, left in place"
        case .problem: "Problems"
        }
    }

    private func bucketSubtitle(_ bucket: ExternalDriveBucket) -> String? {
        switch bucket {
        case .needsOrganizing: "Wrong dates, conversions or folders"
        case .alreadyOnDestination: "Identical copies, the originals can go"
        case .ready, .notMedia, .problem: nil
        }
    }

    private func glyph(_ bucket: ExternalDriveBucket) -> Glyph {
        switch bucket {
        case .ready: .checkmark
        case .needsOrganizing: .calendar
        case .alreadyOnDestination: .drive
        case .notMedia: .document
        case .problem: .warning
        }
    }

    private func color(_ bucket: ExternalDriveBucket) -> Color {
        switch bucket {
        case .ready: Palette.green
        case .needsOrganizing: Palette.accent
        case .alreadyOnDestination, .notMedia: Palette.secondary
        case .problem: Palette.orange
        }
    }
}
