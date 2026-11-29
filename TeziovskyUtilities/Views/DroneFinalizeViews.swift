import AppKit
import SwiftUI

// MARK: - Finalize step indicator

struct DroneStepIndicator: View {
    let current: DroneFinalizeStep

    private let steps: [DroneFinalizeStep] = [.merge, .cleanup, .flatten]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.element) { index, step in
                let state = state(for: step)
                HStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .fill(state == .upcoming ? Color.secondary.opacity(0.2) : Color.accentColor)
                            .frame(width: 26, height: 26)
                        if state == .done {
                            Image(systemName: "checkmark")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                        } else {
                            Text("\(step.stepNumber)")
                                .font(.caption.bold())
                                .foregroundStyle(state == .upcoming ? Color.secondary : .white)
                        }
                    }
                    Text(step.shortTitle)
                        .font(.subheadline)
                        .fontWeight(state == .current ? .semibold : .regular)
                        .foregroundStyle(state == .upcoming ? Color.secondary : .primary)
                }
                if index < steps.count - 1 {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.2))
                        .frame(height: 1)
                        .frame(maxWidth: 40)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private enum State { case done, current, upcoming }

    private func state(for step: DroneFinalizeStep) -> State {
        if current == .done { return .done }
        if step.rawValue < current.rawValue { return .done }
        if step == current { return .current }
        return .upcoming
    }
}

// MARK: - Step container

struct DroneStepContainer<Content: View>: View {
    let step: DroneFinalizeStep
    let description: String
    let isRunning: Bool
    let statusMessage: String?
    let actionTitle: String
    let actionRole: ButtonRole?
    let actionDisabled: Bool
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                Label(step.title, systemImage: step.systemImage)
                    .font(.title3.weight(.semibold))
                Text(description)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                // Actions come before the (often long) step content, so reaching them takes no scrolling.
                HStack {
                    if isRunning {
                        ProgressView()
                            .controlSize(.small)
                        Text(statusMessage ?? "Working…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(actionTitle, role: actionRole, action: action)
                        .pillActionButton(prominent: true)
                        .keyboardShortcut(.defaultAction)
                        .help("\(actionTitle) (↩)")
                        .disabled(isRunning || actionDisabled)
                }

                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Merge step

struct DroneMergeStepView: View {
    let pairs: [DronePairMetadata]
    let isRunning: Bool
    let statusMessage: String?
    let action: () -> Void

    private var description: String {
        "Copy each original's creation/modification dates and (for video) its container metadata "
            + "onto the matching compressed file. Nothing is deleted in this step."
    }

    var body: some View {
        DroneStepContainer(
            step: .merge,
            description: description,
            isRunning: isRunning,
            statusMessage: statusMessage,
            actionTitle: pairs.isEmpty ? "Continue" : "Merge",
            actionRole: nil,
            actionDisabled: false,
            action: action
        ) {
            if pairs.isEmpty {
                Text("No compressed/original pairs found to merge. You can continue to the next step.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 12) {
                    ForEach(pairs) { pair in
                        DronePairMetadataCard(pair: pair)
                    }
                    DroneMergeLegend()
                }
            }
        }
    }
}

private struct DroneMergeLegend: View {
    var body: some View {
        HStack(spacing: 20) {
            HStack(spacing: 6) {
                Circle()
                    .fill(Color.green.opacity(0.9))
                    .frame(width: 7, height: 7)
                Text("Values that will be updated")
            }
            HStack(spacing: 6) {
                Image(systemName: "arrow.right")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Color.green.opacity(0.9))
                Text("Copied from original")
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary.opacity(0.85))
    }
}

private struct DronePairMetadataCard: View {
    let pair: DronePairMetadata

    private var sizeReductionLabel: String? {
        guard let originalBytes = pair.original?.fileSizeBytes,
              let compressedBytes = pair.compressed?.fileSizeBytes,
              originalBytes > 0,
              compressedBytes < originalBytes else { return nil }
        let percent = Int((Double(originalBytes - compressedBytes) / Double(originalBytes) * 100).rounded())
        guard percent > 0 else { return nil }
        return "-\(percent)% size"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: pair.isVideo ? "film" : "photo")
                    .foregroundStyle(.secondary.opacity(0.8))
                Text(pair.finalName)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
                if let sizeReductionLabel {
                    Text(sizeReductionLabel)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Color.green.opacity(0.9))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.green.opacity(0.14)))
                }
            }

            if let original = pair.original, let compressed = pair.compressed {
                DroneMetadataCompareTable(original: original, compressed: compressed)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .padding(.vertical, 8)
            }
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

private struct DroneMetadataCompareTable: View {
    let original: MediaMetadataSnapshot
    let compressed: MediaMetadataSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                Text("Property")
                    .frame(width: 88, alignment: .leading)
                Text("Original")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear
                    .frame(width: 28)
                Text("After merge")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary.opacity(0.7))
            .textCase(.uppercase)

            Divider().opacity(0.35)

            VStack(spacing: 7) {
                compareRow(
                    "Size",
                    original: DroneFormat.size(original.fileSizeBytes),
                    after: DroneFormat.size(compressed.fileSizeBytes)
                )
                compareRow(
                    "Created",
                    original: DroneFormat.date(original.creationDate),
                    after: DroneFormat.date(compressed.creationDate),
                    copiedFromOriginal: DroneFormat.date(original.creationDate)
                )
                compareRow(
                    "Modified",
                    original: DroneFormat.date(original.modificationDate),
                    after: DroneFormat.date(compressed.modificationDate),
                    copiedFromOriginal: DroneFormat.date(original.modificationDate)
                )
                if original.dimensions != nil || compressed.dimensions != nil {
                    compareRow(
                        "Resolution",
                        original: original.dimensions ?? "—",
                        after: compressed.dimensions ?? "—"
                    )
                }
                if original.duration != nil || compressed.duration != nil {
                    compareRow(
                        "Duration",
                        original: original.duration ?? "—",
                        after: compressed.duration ?? "—"
                    )
                }
            }
        }
    }

    private func compareRow(
        _ property: String,
        original: String,
        after: String,
        copiedFromOriginal: String? = nil
    ) -> some View {
        let willUpdate = copiedFromOriginal.map { after != $0 } ?? false

        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(property)
                .font(.callout)
                .foregroundStyle(.secondary.opacity(0.85))
                .frame(width: 88, alignment: .leading)

            Text(original)
                .font(.body.monospaced())
                .foregroundStyle(.primary.opacity(0.85))
                .frame(maxWidth: .infinity, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.65)

            Group {
                if willUpdate {
                    Image(systemName: "arrow.right")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Color.green.opacity(0.9))
                }
            }
            .frame(width: 28)

            afterMergeValue(current: after, newValue: willUpdate ? copiedFromOriginal : nil)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func afterMergeValue(current: String, newValue: String?) -> some View {
        Group {
            if let newValue {
                Text("""
                    \(Text(current).strikethrough().foregroundStyle(.secondary.opacity(0.65)))  \
                    \(Text(newValue).foregroundStyle(.green.opacity(0.92)))
                    """)
                    .font(.body.monospaced())
            } else {
                Text(current)
                    .font(.body.monospaced())
                    .foregroundStyle(.primary.opacity(0.85))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
    }
}

// MARK: - Done step

struct DroneDoneStepView: View {
    let projectPath: String?
    let config: DroneFinalizeConfig
    let onChooseAnother: () -> Void

    private var description: String {
        "Delivery files are ready in the project folder."
            + (config.preserveOrientationOnFlatten ? " Orientation subfolders were preserved where needed." : "")
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                Label("Finished", systemImage: "checkmark.seal.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.green)
                Text(description)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    if let projectPath {
                        Button("Reveal in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: projectPath)])
                        }
                        .pillActionButton()
                        .help("Reveal the project folder in Finder (⇧⌘R)")
                    }
                    Spacer()
                    Button("Choose Another Folder", action: onChooseAnother)
                        .pillActionButton(prominent: true)
                        .help("Choose another project folder (⌘O)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
