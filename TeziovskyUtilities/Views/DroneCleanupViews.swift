import AppKit
import SwiftUI

// MARK: - Cleanup step

struct DroneCleanupStepView: View {
    let plan: DroneFinalizePlan?
    let config: DroneFinalizeConfig
    let isRunning: Bool
    let statusMessage: String?
    let action: () -> Void

    private var description: String {
        "Move each original to the Trash and remove the “\(config.normalizedSuffix)” suffix "
            + "from the compressed file names."
    }

    var body: some View {
        DroneStepContainer(
            step: .cleanup,
            description: description,
            isRunning: isRunning,
            statusMessage: statusMessage,
            actionTitle: DroneFinalizeStep.cleanup.actionTitle,
            actionRole: .destructive,
            actionDisabled: false,
            action: action
        ) {
            DroneCleanupChangesView(
                matchedPairs: plan?.matchedPairs ?? [],
                unmatched: plan?.unmatchedCompressed ?? []
            )
            if let conflicts = plan?.conflicts, !conflicts.isEmpty {
                DroneKeptFilesList(
                    title: "Skipped — the final name is already taken",
                    note: "These compressed files are not renamed and stay in “\(config.exportDirectoryName)/”.",
                    files: conflicts
                )
            }
        }
    }
}

struct DroneCleanupChangesView: View {
    let matchedPairs: [DroneMatchedPair]
    let unmatched: [DroneRenameOnly]

    private var renameCount: Int { matchedPairs.count + unmatched.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !matchedPairs.isEmpty || !unmatched.isEmpty {
                DroneCleanupSummaryBadges(
                    trashCount: matchedPairs.count,
                    renameCount: renameCount
                )

                VStack(spacing: 10) {
                    ForEach(matchedPairs, id: \.compressedName) { pair in
                        DroneCleanupMatchedPairCard(pair: pair)
                    }
                    ForEach(unmatched, id: \.originalName) { item in
                        DroneCleanupRenameOnlyCard(item: item)
                    }
                }

                DroneCleanupLegend()
            }
        }
    }
}

enum DroneCleanupStyle {
    static let delete = Color.red
    static let rename = Color.teal
}

struct DroneCleanupSummaryBadges: View {
    let trashCount: Int
    let renameCount: Int

    var body: some View {
        HStack(spacing: 10) {
            if trashCount > 0 {
                summaryBadge(
                    icon: "trash",
                    label: fileCountLabel(trashCount, noun: "Trash"),
                    tint: DroneCleanupStyle.delete
                )
            }
            if renameCount > 0 {
                summaryBadge(
                    icon: "doc",
                    label: fileCountLabel(renameCount, noun: "rename"),
                    tint: DroneCleanupStyle.rename
                )
            }
        }
    }

    private func fileCountLabel(_ count: Int, noun: String) -> String {
        "\(count) file\(count == 1 ? "" : "s") to \(noun)"
    }

    private func summaryBadge(icon: String, label: String, tint: Color) -> some View {
        Label(label, systemImage: icon)
            .font(.callout.weight(.medium))
            .foregroundStyle(tint.opacity(0.92))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(tint.opacity(0.14)))
    }
}

struct DroneCleanupLegend: View {
    var body: some View {
        HStack(spacing: 20) {
            legendItem(color: DroneCleanupStyle.delete, text: "File will be moved to Trash")
            legendItem(color: DroneCleanupStyle.rename, text: "File will be renamed (suffix removed)")
        }
        .font(.callout)
        .foregroundStyle(.secondary.opacity(0.85))
    }

    private func legendItem(color: Color, text: String) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color.opacity(0.9))
                .frame(width: 7, height: 7)
            Text(text)
        }
    }
}

struct DroneCleanupMatchedPairCard: View {
    let pair: DroneMatchedPair

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "doc")
                    .foregroundStyle(.secondary.opacity(0.8))
                Text(pair.finalName)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            DroneCleanupActionRow(
                kind: .delete,
                from: pair.sourceName,
                to: "Trash"
            )
            DroneCleanupActionRow(
                kind: .rename,
                from: pair.compressedName,
                to: pair.finalName
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.quaternary.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }
}

struct DroneCleanupRenameOnlyCard: View {
    let item: DroneRenameOnly

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "doc")
                    .foregroundStyle(.secondary.opacity(0.8))
                Text(item.finalName)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            DroneCleanupActionRow(
                kind: .rename,
                from: item.originalName,
                to: item.finalName
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.quaternary.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }
}

struct DroneCleanupActionRow: View {
    enum Kind {
        case delete
        case rename

        var badge: String {
            switch self {
            case .delete: return "DELETE"
            case .rename: return "RENAME"
            }
        }

        var tint: Color {
            switch self {
            case .delete: return DroneCleanupStyle.delete
            case .rename: return DroneCleanupStyle.rename
            }
        }
    }

    let kind: Kind
    let from: String
    let to: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(kind.badge)
                .font(.caption2.weight(.bold))
                .foregroundStyle(kind.tint.opacity(0.95))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(kind.tint.opacity(0.14))
                )

            actionText
                .font(.body.monospaced())
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var actionText: Text {
        Text("""
            \(Text(from).foregroundStyle(.secondary.opacity(0.85)))\
            \(Text("  →  ").foregroundStyle(.secondary.opacity(0.55)))\
            \(Text(to).foregroundStyle(kind.tint.opacity(0.92)))
            """)
    }
}
