import SwiftUI

/// A file that needs attention: an orange triangle, its path, why, and a button when there is something to show.
struct IssueRow: View {
    let path: String
    let message: String
    var reveal: (() -> Void)?

    var body: some View {
        GroupRow(path.isEmpty ? message : path, subtitle: path.isEmpty ? nil : message, minHeight: 50) {
            RowIcon(.warning, color: Palette.orange)
        } trailing: {
            if let reveal {
                Button("Reveal", action: reveal)
                    .buttonStyle(.small)
                    .help("Reveal in Finder")
                    .accessibilityLabel("Reveal \(path) in Finder")
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// The folder a workflow works on, with "Change…" unless work is running.
struct FolderRow: View {
    let path: String
    var change: (() -> Void)?

    var body: some View {
        GroupRow(
            (path as NSString).lastPathComponent, subtitle: AppText.path(path), minHeight: 50
        ) {
            GlyphIcon(glyph: .folder, size: 19)
                .foregroundStyle(Palette.accent)
        } trailing: {
            if let change {
                Button("Change…", action: change)
                    .buttonStyle(.small)
                    .help("Choose another folder (⌘O)")
            }
        }
        .help(path)
    }
}

/// How far a running operation is: "612 of 1,284 files", the bar and the current file.
struct ProgressGroup: View {
    let title: String
    let fraction: Double
    let detail: String

    var body: some View {
        RowGroup {
            VStack(alignment: .leading, spacing: 9) {
                Text(title)
                    .monospacedDigit()
                    .frame(minHeight: 18)
                ProgressView(value: fraction)
                    .progressViewStyle(.bar)
                    .accessibilityLabel(title)
                Text(detail.isEmpty ? " " : detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(minHeight: 18)
            }
            .font(.system(size: 13))
            .padding(14)
        }
    }
}
