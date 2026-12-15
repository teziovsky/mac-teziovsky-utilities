import AppKit
import SwiftUI

enum LocalMediaListLimit {
    /// Rows beyond this are behind "Show all", so folders with thousands of files stay responsive.
    static let files = 300
}

/// The files of one preview that match the filter, under folder rows with a tri-state checkbox.
struct LocalMediaTreeGroup<Item: Identifiable, Row: View, Accessory: View>: View {
    let title: String
    var service: LocalPhotosService
    let items: [Item]
    let path: (Item) -> String
    let filter: String
    let step: LocalMediaStep
    /// A file's row, with how many folders it sits under.
    let row: (Item, Int) -> Row
    let accessory: Accessory
    @State private var collapsed: Set<String> = []
    @State private var showsAll = false
    @State private var cache = LocalMediaTreeCache()

    init(
        title: String, service: LocalPhotosService, items: [Item], path: @escaping (Item) -> String,
        filter: String, step: LocalMediaStep, @ViewBuilder row: @escaping (Item, Int) -> Row,
        @ViewBuilder accessory: () -> Accessory = { EmptyView() }
    ) {
        self.title = title
        self.service = service
        self.items = items
        self.path = path
        self.filter = filter
        self.step = step
        self.row = row
        self.accessory = accessory()
    }

    var body: some View {
        let tree = cache.tree(paths: items.map(path), filter: filter, collapsed: collapsed)
        let limited = showsAll
            ? (rows: tree.rows, isTruncated: false)
            : LocalMediaTree.limitedRows(tree.rows, fileLimit: LocalMediaListLimit.files)
        LazyRowGroup(title, items: limited.rows) { treeRow in
            switch treeRow.kind {
            case let .folder(path, title, filePaths):
                folderRow(path: path, title: title, filePaths: filePaths, depth: treeRow.depth)
            case let .file(index):
                row(items[tree.matching[index]], treeRow.depth)
            }
        } trailer: {
            if tree.matching.isEmpty {
                GroupRow(
                    Text("No files match “\(filter.trimmingCharacters(in: .whitespaces))”.")
                        .foregroundStyle(Palette.secondary)
                ) { EmptyView() } trailing: { EmptyView() }
            } else if limited.isTruncated {
                ShowAllRow(count: tree.matching.count) { showsAll = true }
            }
        } accessory: {
            accessory
        }
    }

    private func folderRow(path: String, title: String, filePaths: [String], depth: Int) -> some View {
        let isCollapsed = collapsed.contains(path)
        let selection = service.selection(of: filePaths, in: step)
        return GroupRow(
            Text(title).fontWeight(.semibold), minHeight: 38,
            indent: LocalMediaFileRow<EmptyView>.indent * CGFloat(depth), truncation: .middle
        ) {
            Button {
                if isCollapsed { collapsed.remove(path) } else { collapsed.insert(path) }
            } label: {
                RowChevron(isExpanded: !isCollapsed)
                    .padding(6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(-6)
            .accessibilityLabel(isCollapsed ? "Expand \(title)" : "Collapse \(title)")
            .help(isCollapsed ? "Show the files in this folder" : "Hide the files in this folder")
            FolderCheckbox(label: selection.checkboxAccessibilityLabel(folder: title), selection: selection) {
                service.setExcluded(selection.excludesOnClick, paths: filePaths, in: step)
            }
            .help(selection.checkboxHelp)
            RowIcon(.folder)
                .frame(width: 17)
        } trailing: {
            RowValue(AppText.count(filePaths.count, "file"))
        }
    }
}

/// A file in a preview: the include checkbox (unticked files are left unchanged by that step),
/// its icon, name and what happens to it.
struct LocalMediaFileRow<Trailing: View>: View {
    /// Per folder level: the width of a folder's arrow, so checkboxes of a folder's files and
    /// of its subfolders line up.
    static var indent: CGFloat { 24 }

    enum Outcome {
        case done
        case failed
    }

    var service: LocalPhotosService
    let path: String
    let fileURL: URL
    let step: LocalMediaStep
    let isVideo: Bool
    let depth: Int
    let detail: Text
    let outcome: Outcome?
    let trailing: Trailing

    init(
        service: LocalPhotosService, path: String, fileURL: URL, step: LocalMediaStep, isVideo: Bool, depth: Int,
        detail: Text, outcome: Outcome? = nil, @ViewBuilder trailing: () -> Trailing
    ) {
        self.service = service
        self.path = path
        self.fileURL = fileURL
        self.step = step
        self.isVideo = isVideo
        self.depth = depth
        self.detail = detail
        self.outcome = outcome
        self.trailing = trailing()
    }

    private var isIncluded: Bool { !service.isExcluded(path: path, in: step) }

    var body: some View {
        GroupRow(
            Text((path as NSString).lastPathComponent),
            subtitle: isIncluded ? detail : Text("Excluded, this file stays unchanged"),
            minHeight: 48, indent: Self.indent * CGFloat(depth), truncation: .middle
        ) {
            Toggle("Include \(path)", isOn: Binding(
                get: { isIncluded }, set: { service.setExcluded(!$0, path: path, in: step) }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()
            .help(isIncluded ? "Untick to leave this file unchanged" : "Excluded, this file stays unchanged")
            icon
        } trailing: {
            if isIncluded { trailing }
        }
        .help(path)
        .contextMenu { RevealButton(url: fileURL) }
    }

    @ViewBuilder
    private var icon: some View {
        switch outcome {
        case .done:
            RowIcon(.checkmark, color: Palette.green)
        case .failed:
            RowIcon(.warning, color: Palette.orange)
        case nil:
            RowIcon(isVideo ? .film : .photo, color: isIncluded ? Palette.accent : Palette.secondary)
        }
    }
}

extension LocalMediaFileRow where Trailing == EmptyView {
    init(
        service: LocalPhotosService, path: String, fileURL: URL, step: LocalMediaStep, isVideo: Bool, depth: Int,
        detail: Text
    ) {
        self.init(
            service: service, path: path, fileURL: fileURL, step: step, isVideo: isVideo, depth: depth, detail: detail
        ) { EmptyView() }
    }
}

/// The last row of a shortened list.
struct ShowAllRow: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            GroupRow(
                Text("Show all \(AppText.count(count, "file"))").foregroundStyle(Palette.accent), minHeight: 38
            ) { EmptyView() } trailing: { EmptyView() }
        }
        .buttonStyle(RowButtonStyle())
    }
}

struct RevealButton: View {
    let url: URL

    var body: some View {
        Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }
}
