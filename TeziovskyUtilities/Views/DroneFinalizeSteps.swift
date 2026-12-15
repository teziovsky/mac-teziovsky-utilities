import SwiftUI

/// The three finalize steps and the result: Merge dates, Clean up, Flatten folders, Delivery files.
struct DroneFinalizeSteps: View {
    var finalizer: DroneFinalizer
    let path: String
    let changeFolder: () -> Void
    let changeSettings: () -> Void

    private var plan: DroneFinalizePlan { finalizer.plan ?? DroneFinalizePlan() }
    private var config: DroneFinalizeConfig { finalizer.config }
    private var export: String { config.exportDirectoryName }

    var body: some View {
        switch finalizer.step {
        case .merge: merge
        case .cleanup: cleanup
        case .flatten: flatten
        case .done: done
        }
    }

    /// What a running or only partly undone step reports.
    @ViewBuilder
    private var status: some View {
        if let message = finalizer.statusMessage {
            RowGroup {
                GroupRow(Text(message).foregroundStyle(Palette.secondary)) {
                    if finalizer.isRunning {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 18)
                    } else {
                        RowIcon(.warning, color: Palette.orange)
                    }
                } trailing: {
                    EmptyView()
                }
            }
        }
    }

    // MARK: Merge dates

    @ViewBuilder
    private var merge: some View {
        StepHeader("Merge dates", finalizer.pairMetadata.isEmpty
            ? "No compressed file has its original next to it, so there are no dates to copy."
            : "Values in green are copied from the original. Nothing is deleted.")
        status
        ForEach(finalizer.pairMetadata, content: DronePairTable.init)
    }

    // MARK: Clean up

    @ViewBuilder
    private var cleanup: some View {
        StepHeader("Clean up", "Originals go to the Trash and the compressed files lose the "
            + "“\(config.normalizedSuffix)” suffix.")
        status
        if !plan.matchedPairs.isEmpty {
            LazyRowGroup(
                "Move to the Trash", items: plan.matchedPairs.map { FileItem(path: $0.sourceRelativePath) }
            ) { file in
                let parts = DroneText.split(file.path)
                GroupRow(parts.name, subtitle: folder(parts.folder), minHeight: 50) {
                    RowIcon(.trash, color: Palette.red)
                } trailing: {
                    RowValue(AppText.size(originalSize(of: file.path)))
                }
            }
        }
        let renames = plan.matchedPairs.map { Rename(old: $0.compressedRelativePath, new: $0.finalRelativePath) }
            + plan.unmatchedCompressed.map { Rename(old: $0.originalRelativePath, new: $0.finalRelativePath) }
        if !renames.isEmpty {
            LazyRowGroup("Rename", items: renames) { rename in
                GroupRow(
                    DroneText.split(rename.new).name, subtitle: "Now \(DroneText.split(rename.old).name)",
                    minHeight: 50, leading: RowIcon(.document)
                )
            }
        }
        if !plan.conflicts.isEmpty {
            keptFiles(
                "Not renamed", files: plan.conflicts, detail: "The final name is already taken, so it stays as it is"
            )
        }
    }

    private struct FileItem: Identifiable {
        let path: String
        var id: String { path }
    }

    private struct Rename: Identifiable {
        let old: String
        let new: String
        var id: String { old }
    }

    private func folder(_ folder: String?) -> String {
        folder.map { "\(export)/\($0)" } ?? export
    }

    private func originalSize(of path: String) -> Int64? {
        finalizer.pairMetadata.first { $0.sourceName == path }?.original?.fileSizeBytes
    }

    private func keptFiles(_ title: String, files: [String], detail: String) -> some View {
        LazyRowGroup(title, items: files.map(FileItem.init)) { file in
            GroupRow(
                file.path, subtitle: detail, minHeight: 50, leading: RowIcon(.document, color: Palette.secondary)
            )
        }
    }

    // MARK: Flatten folders

    @ViewBuilder
    private var flatten: some View {
        let kept = (plan.leftoverFiles + plan.conflicts).sorted()
        let raw = config.rawDirectoryName
        StepHeader("Flatten folders", DroneText.flattenSubtitle(config))
        status
        if !plan.finalMediaNames.isEmpty {
            LazyRowGroup("Move into the project folder", items: plan.finalMediaNames.map(FileItem.init)) { file in
                let parts = DroneText.split(file.path)
                GroupRow(
                    config.preserveOrientationOnFlatten ? file.path : parts.name,
                    subtitle: "From \(folder(parts.folder))", minHeight: 50, leading: RowIcon(.arrowUp)
                )
            }
        }
        if kept.isEmpty || !config.keepRawAfterFinalize {
            RowGroup("Move to the Trash") {
                if kept.isEmpty {
                    GroupRow(
                        export, subtitle: "Empty after the moves", minHeight: 50,
                        leading: RowIcon(.trash, color: Palette.red)
                    )
                }
                if !config.keepRawAfterFinalize {
                    rawRow(raw, subtitle: "Original footage, removed by your settings", glyph: .trash,
                           color: Palette.red)
                }
            }
        }
        if config.keepRawAfterFinalize || !kept.isEmpty {
            RowGroup("Stays") {
                if config.keepRawAfterFinalize {
                    rawRow(raw, subtitle: "Original footage, kept by your settings", glyph: .folder,
                           color: Palette.secondary)
                }
                ForEach(kept, id: \.self) { file in
                    GroupRow(
                        "\(export)/\(file)", subtitle: "Not a finished media file", minHeight: 50,
                        leading: RowIcon(.document, color: Palette.secondary)
                    )
                }
            }
        }
    }

    private func rawRow(_ name: String, subtitle: String, glyph: Glyph, color: Color) -> some View {
        GroupRow(name, subtitle: subtitle, minHeight: 50) {
            RowIcon(glyph, color: color)
        } trailing: {
            Button("Change…", action: changeSettings)
                .buttonStyle(.small)
                .help("Open the Drone settings")
        }
    }

    // MARK: Delivery files

    @ViewBuilder
    private var done: some View {
        StepHeader("Delivery files are ready", DroneText.doneSubtitle(config))
        status
        RowGroup { FolderRow(path: path, change: changeFolder) }
        if !plan.finalMediaNames.isEmpty {
            LazyRowGroup("Delivered", items: plan.finalMediaNames.map(FileItem.init)) { file in
                let parts = DroneText.split(file.path)
                GroupRow(
                    parts.name, subtitle: config.preserveOrientationOnFlatten ? parts.folder : nil, minHeight: 50
                ) {
                    RowIcon(MediaFileClassifier.isVideo(parts.name) ? .film : .photo)
                } trailing: {
                    if let size = deliveredSize(of: file.path) {
                        RowValue(AppText.size(size))
                    }
                }
            }
        }
    }

    private func deliveredSize(of path: String) -> Int64? {
        finalizer.pairMetadata.first { $0.finalName == path }?.compressed?.fileSizeBytes
    }
}

/// An original beside its compressed copy, with the dates the copy gets in green.
private struct DronePairTable: View {
    let pair: DronePairMetadata

    var body: some View {
        RowGroup((DroneText.split(pair.finalName).name as NSString).deletingPathExtension) {
            if let original = pair.original, let compressed = pair.compressed {
                table(original, compressed)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
                    .padding(14)
            }
        } accessory: {
            if let reduction = DroneText.sizeReduction(
                original: pair.original?.fileSizeBytes, compressed: pair.compressed?.fileSizeBytes
            ) {
                Text(reduction)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.secondary)
            }
        }
    }

    private func table(_ original: MediaMetadataSnapshot, _ compressed: MediaMetadataSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            columns(
                Text(""), Text("Original").foregroundStyle(Palette.secondary),
                Text("Compressed, after merge").foregroundStyle(Palette.secondary)
            )
            .font(.system(size: 12))
            row("Size", AppText.size(original.fileSizeBytes), AppText.size(compressed.fileSizeBytes))
            dateRow("Created", original.creationDate, compressed.creationDate)
            dateRow("Modified", original.modificationDate, compressed.modificationDate)
            if original.dimensions != compressed.dimensions {
                row("Resolution", original.dimensions ?? "Unknown", compressed.dimensions ?? "Unknown")
            }
            if original.duration != nil || compressed.duration != nil {
                row("Duration", original.duration ?? "Unknown", compressed.duration ?? "Unknown")
            }
        }
        .font(.system(size: 13))
        .monospacedDigit()
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func row(_ label: String, _ original: String, _ compressed: String) -> some View {
        columns(Text(label).foregroundStyle(Palette.secondary), Text(original), Text(compressed))
    }

    /// The copy takes the original's date; without one it keeps its own.
    private func dateRow(_ label: String, _ original: Date?, _ compressed: Date?) -> some View {
        columns(
            Text(label).foregroundStyle(Palette.secondary),
            Text(original.map(AppDateText.dateTime) ?? "Unknown"),
            original.map { Text(AppDateText.dateTime($0)).fontWeight(.semibold).foregroundStyle(Palette.green) }
                ?? Text(compressed.map(AppDateText.dateTime) ?? "Unknown")
        )
    }

    private func columns(_ label: Text, _ original: Text, _ compressed: Text) -> some View {
        HStack(spacing: 12) {
            label.frame(width: 92, alignment: .leading)
            original.frame(maxWidth: .infinity, alignment: .leading)
            compressed.frame(maxWidth: .infinity, alignment: .leading)
        }
        .lineLimit(1)
        .frame(minHeight: 18)
        .accessibilityElement(children: .combine)
    }
}
