import AppKit
import SwiftUI

// MARK: - Flatten step

struct DroneFlattenStepView: View {
    let plan: DroneFinalizePlan?
    let config: DroneFinalizeConfig
    let isRunning: Bool
    let statusMessage: String?
    let action: () -> Void

    private var description: String {
        if config.preserveOrientationOnFlatten {
            let vertical = config.verticalDirectoryName
            let horizontal = config.horizontalDirectoryName
            let orientation = "keeping “\(vertical)/” and “\(horizontal)/” when used"
            let exportRemoval = "then remove “\(config.exportDirectoryName)/”."
            let rawNote = config.keepRawAfterFinalize
                ? " The “\(config.rawDirectoryName)/” folder is kept."
                : " The “\(config.rawDirectoryName)/” folder is moved to the Trash."
            return "Move finished media into the project folder (\(orientation)), \(exportRemoval)\(rawNote)"
        }
        let rawNote = config.keepRawAfterFinalize
            ? " The “\(config.rawDirectoryName)/” folder is kept."
            : " The “\(config.rawDirectoryName)/” folder is also moved to the Trash."
        return """
            Move the finished media into the project folder, then move the “\(config.exportDirectoryName)/” folder to \
            the Trash.\(rawNote)
            """
    }

    var body: some View {
        DroneStepContainer(
            step: .flatten,
            description: description,
            isRunning: isRunning,
            statusMessage: statusMessage,
            actionTitle: DroneFinalizeStep.flatten.actionTitle,
            actionRole: .destructive,
            actionDisabled: false,
            action: action
        ) {
            DroneFlattenChangesView(
                mediaNames: plan?.finalMediaNames.sorted() ?? [],
                keptFiles: ((plan?.leftoverFiles ?? []) + (plan?.conflicts ?? [])).sorted(),
                config: config
            )
        }
    }
}

enum DroneFlattenStyle {
    static let moveUp = Color.teal
    static let trash = Color.red
    static let result = Color.green
}

struct DroneFlattenChangesView: View {
    let mediaNames: [String]
    let keptFiles: [String]
    let config: DroneFinalizeConfig

    /// Folders moved to the Trash, with what they still contain at that point.
    private var trashFolders: [(name: String, contents: String)] {
        var folders: [(name: String, contents: String)] = []
        if !config.keepRawAfterFinalize {
            folders.append((config.rawDirectoryName, "Raw footage"))
        }
        if keptFiles.isEmpty {
            folders.append((config.exportDirectoryName, "Empty after moves"))
        }
        return folders
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            DroneFlattenSummaryBar(
                fileCount: mediaNames.count,
                folderCount: trashFolders.count,
                preserveOrientationOnFlatten: config.preserveOrientationOnFlatten
            )

            VStack(alignment: .leading, spacing: 0) {
                DroneFlattenMoveUpSection(
                    mediaNames: mediaNames,
                    exportDirectoryName: config.exportDirectoryName
                )

                Divider()
                    .opacity(0.35)
                    .padding(.vertical, 12)

                DroneFlattenTrashSection(folders: trashFolders)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.quaternary.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
            )

            if !keptFiles.isEmpty {
                DroneKeptFilesList(
                    title: "Stays in “\(config.exportDirectoryName)/” — not deleted",
                    note: "These files are not part of the delivery, so “\(config.exportDirectoryName)/” is kept.",
                    files: keptFiles
                )
            }
        }
    }
}

/// Files the finalize step leaves untouched, listed so nothing disappears unannounced.
struct DroneKeptFilesList: View {
    let title: String
    let note: String
    let files: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: "tray.full")
                .font(.body.weight(.semibold))
                .foregroundStyle(.orange)
            Text(note)
                .font(.callout)
                .foregroundStyle(.secondary)
            ForEach(files.prefix(30), id: \.self) { file in
                Text(file)
                    .font(.callout.monospaced())
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if files.count > 30 {
                Text("And \(files.count - 30) more…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.orange.opacity(0.08))
        )
    }
}

struct DroneFlattenSummaryBar: View {
    let fileCount: Int
    let folderCount: Int
    let preserveOrientationOnFlatten: Bool

    var body: some View {
        HStack(spacing: 10) {
            summaryPill(
                icon: "arrow.up",
                label: "\(fileCount) file\(fileCount == 1 ? "" : "s") move up",
                tint: DroneFlattenStyle.moveUp
            )
            Text("+")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.secondary.opacity(0.7))
            summaryPill(
                icon: "trash",
                label: "\(folderCount) folders removed",
                tint: DroneFlattenStyle.trash
            )
            Text("=")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.secondary.opacity(0.7))
            summaryPill(
                icon: "folder",
                label: preserveOrientationOnFlatten ? "Organized project folder" : "Flat project folder",
                tint: DroneFlattenStyle.result
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryPill(icon: String, label: String, tint: Color) -> some View {
        Label(label, systemImage: icon)
            .font(.callout.weight(.medium))
            .foregroundStyle(tint.opacity(0.92))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(tint.opacity(0.14)))
    }
}

struct DroneFlattenMoveUpSection: View {
    let mediaNames: [String]
    let exportDirectoryName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(
                title: "Move up into project folder",
                icon: "arrow.up",
                tint: DroneFlattenStyle.moveUp,
                count: mediaNames.count
            )

            if mediaNames.isEmpty {
                Text("No media files to move.")
                    .font(.callout)
                    .foregroundStyle(.secondary.opacity(0.85))
            } else {
                VStack(spacing: 8) {
                    ForEach(mediaNames.prefix(60), id: \.self) { name in
                        DroneFlattenMoveUpRow(
                            from: "\(exportDirectoryName)/\(name)",
                            to: name
                        )
                    }
                    if mediaNames.count > 60 {
                        Text("And \(mediaNames.count - 60) more…")
                            .font(.footnote)
                            .foregroundStyle(.secondary.opacity(0.85))
                    }
                }
            }
        }
    }
}

struct DroneFlattenTrashSection: View {
    let folders: [(name: String, contents: String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(
                title: "Move to Trash",
                icon: "trash",
                tint: DroneFlattenStyle.trash,
                count: folders.count
            )

            VStack(spacing: 8) {
                if folders.isEmpty {
                    Text("Nothing is moved to the Trash.")
                        .font(.callout)
                        .foregroundStyle(.secondary.opacity(0.85))
                }
                ForEach(folders, id: \.name) { folder in
                    DroneFlattenTrashRow(folderName: folder.name, contents: folder.contents)
                }
            }
        }
    }
}

func sectionHeader(title: String, icon: String, tint: Color, count: Int) -> some View {
    HStack {
        Label(title, systemImage: icon)
            .font(.body.weight(.semibold))
            .foregroundStyle(tint.opacity(0.9))
        Spacer()
        Text("\(count) item\(count == 1 ? "" : "s")")
            .font(.callout)
            .foregroundStyle(.secondary.opacity(0.85))
    }
}

struct DroneFlattenMoveUpRow: View {
    let from: String
    let to: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "doc")
                .foregroundStyle(.secondary.opacity(0.75))

            Text("""
                \(Text(from).foregroundStyle(.secondary.opacity(0.85)))\
                \(Text("  →  ").foregroundStyle(.secondary.opacity(0.55)))\
                \(Text(to).foregroundStyle(DroneFlattenStyle.moveUp.opacity(0.92)))
                """)
                .font(.body.monospaced())
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            Image(systemName: "checkmark.circle.fill")
                .font(.body)
                .foregroundStyle(DroneFlattenStyle.moveUp.opacity(0.85))
        }
    }
}

struct DroneFlattenTrashRow: View {
    let folderName: String
    let contents: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "folder.fill")
                .foregroundStyle(DroneFlattenStyle.trash.opacity(0.85))

            Text("\(folderName)/")
                .font(.body.monospaced())
                .foregroundStyle(.primary.opacity(0.85))

            Spacer(minLength: 8)

            Text(contents)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary.opacity(0.85))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(Color.primary.opacity(0.08))
                )

            Image(systemName: "checkmark.circle.fill")
                .font(.body)
                .foregroundStyle(DroneFlattenStyle.trash.opacity(0.85))
        }
    }
}
