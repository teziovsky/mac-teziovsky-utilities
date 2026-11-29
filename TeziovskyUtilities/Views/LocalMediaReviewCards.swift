import AppKit
import SwiftUI

struct LocalMediaConversionPreviewCard: View {
    var service: LocalPhotosService
    let filter: String
    let continueWithoutConversion: () -> Void
    @State private var confirmsConversion = false

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Conversion preview")
                        .font(.headline)
                    Text(
                        "\(service.conversionItems.count) HEIC images or legacy videos need conversion."
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    Text("Nothing is converted until you confirm this preview.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if service.conversionItems.isEmpty {
                    conversionCompleteLabel
                }
                navigation
                if !service.conversionItems.isEmpty {
                    Divider()
                    LocalMediaTreeList(
                        service: service,
                        items: service.conversionItems,
                        path: \.sourceRelativePath,
                        filter: filter,
                        step: .conversion
                    ) { item in
                        LocalMediaSelectableRow(
                            service: service,
                            path: item.sourceRelativePath,
                            fileURL: item.sourceURL,
                            step: .conversion
                        ) {
                            LocalMediaConversionRow(item: item)
                        }
                    }
                }
                if !service.replaceablePairs.isEmpty || service.replacementSummary != nil {
                    Divider()
                    LocalMediaReplacementSection(service: service, filter: filter)
                }
            }
        }
        .confirmationDialog(
            "Convert \(service.includedConversionItems.count) files?",
            isPresented: $confirmsConversion,
            titleVisibility: .visible
        ) {
            Button("Convert") { service.convertAll() }
            Button("Cancel", role: .cancel) {}
                .keyboardShortcut(.defaultAction)
        } message: {
            Text("Files convert exactly as shown in the preview. Originals marked "
                + "“Original moved to Trash after verification” go to the Trash once their "
                + "converted copy fully decodes and is complete.")
        }
    }

    private var navigation: some View {
        HStack {
            if !service.conversionItems.isEmpty {
                Button("Skip Conversion", action: continueWithoutConversion)
                    .pillActionButton()
                    .disabled(service.isRunning)
            }
            Spacer()
            if service.conversionItems.isEmpty {
                Button("Continue to Date Preview", action: continueWithoutConversion)
                    .pillActionButton(prominent: true)
                    .keyboardShortcut(.defaultAction)
                    .help("Continue to the date preview (↩)")
                    .disabled(service.isRunning)
            } else {
                Button("Convert \(service.includedConversionItems.count) Files…") {
                    confirmsConversion = true
                }
                .pillActionButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .help("Convert the files in this preview (↩)")
                .disabled(service.isRunning || service.includedConversionItems.isEmpty)
            }
        }
    }

    @ViewBuilder
    private var conversionCompleteLabel: some View {
        if let summary = service.conversionSummary {
            Label(
                "\(summary.converted) converted · \(summary.failed) failed",
                systemImage: summary.failed == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
            )
            .foregroundStyle(summary.failed == 0 ? Color.green : Color.orange)
        } else {
            Label("No media needs conversion.", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        }
    }
}

struct LocalMediaConversionRow: View {
    let item: LocalMediaConversionItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: iconName)
                .foregroundStyle(.blue)
                .frame(width: 20)
                .localMediaRowAnchor()
            VStack(alignment: .leading, spacing: 5) {
                Text(item.sourceRelativePath)
                    .font(.callout.monospaced())
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 6) {
                    Image(systemName: "arrow.turn.down.right")
                    Text(item.destinationRelativePath)
                        .foregroundStyle(.green)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .font(.caption.monospaced())
                Text(item.kind.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Label(
                    item.keepOriginal ? "Original will be kept" : "Original moved to Trash after verification",
                    systemImage: item.keepOriginal ? "doc.on.doc" : "checkmark.shield"
                )
                .font(.caption)
                .foregroundStyle(item.keepOriginal ? Color.secondary : Color.orange)
                if item.destinationWasRenamed {
                    Label("Filename adjusted to avoid an existing file", systemImage: "doc.on.doc")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.04))
        }
    }

    private var iconName: String {
        switch item.kind {
        case .heicToJPEG: return "photo.badge.arrow.down"
        case .legacyVideo: return "film.stack"
        case .remuxVideo: return "shippingbox"
        }
    }
}

struct LocalMediaOrganizationPreviewCard: View {
    var service: LocalPhotosService
    let filter: String
    let goBack: () -> Void
    let finish: () -> Void
    @State private var confirmsOrganization = false

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Organization preview")
                        .font(.headline)
                    Text(LocalMediaKeptSection.previewSummary(
                        moves: service.organizationItems.count,
                        scanned: service.scannedFileCount,
                        alreadyOrganized: service.organizationSkippedCount,
                        kept: service.keptItems.count
                    ))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    Text("No files move until you confirm this preview.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if service.organizationItems.isEmpty {
                    Label("All scanned files are already organized.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
                navigation
                if !service.organizationItems.isEmpty {
                    Divider()
                    LocalMediaTreeList(
                        service: service,
                        items: service.organizationItems,
                        path: \.sourceRelativePath,
                        filter: filter,
                        step: .organization
                    ) { item in
                        LocalMediaSelectableRow(
                            service: service,
                            path: item.sourceRelativePath,
                            fileURL: item.sourceURL,
                            step: .organization
                        ) {
                            LocalMediaOrganizationRow(item: item)
                        }
                    }
                }
                if !service.keptItems.isEmpty {
                    LocalMediaKeptSection(items: service.keptItems)
                }
            }
        }
        .confirmationDialog(
            "Organize \(service.includedOrganizationItems.count) files?",
            isPresented: $confirmsOrganization,
            titleVisibility: .visible
        ) {
            Button("Organize") { service.organizeAll() }
            Button("Cancel", role: .cancel) {}
                .keyboardShortcut(.defaultAction)
        } message: {
            Text("Every file moves exactly as shown in the preview.")
        }
    }

    private var navigation: some View {
        HStack {
            Button("Back to Date Preview", action: goBack)
                .pillActionButton()
                .help("Back to the date preview (⌘[ or Esc)")
            Spacer()
            primaryButton
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        if service.organizationItems.isEmpty {
            Button("Finish", action: finish)
                .pillActionButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .help("Show the summary (↩)")
        } else {
            Button("Organize \(service.includedOrganizationItems.count) Files…") {
                confirmsOrganization = true
            }
            .pillActionButton(prominent: true)
            .keyboardShortcut(.defaultAction)
            .disabled(service.isRunning || service.includedOrganizationItems.isEmpty)
            .help("Move every file exactly as shown in this preview (↩)")
        }
    }
}

struct LocalMediaCompletionCard: View {
    var service: LocalPhotosService
    let reviewRemaining: () -> Void
    let rescan: () -> Void
    let returnHome: () -> Void

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 16) {
                Text("Organization summary")
                    .font(.headline)
                summary
                Text(
                    service.organizationItems.isEmpty
                        ? "The refreshed preview has no remaining moves."
                        : "\(service.organizationItems.count) moves remain in the refreshed preview."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                Divider()
                actions
            }
        }
    }

    @ViewBuilder
    private var summary: some View {
        if let summary = service.organizationSummary {
            Label(
                "\(summary.moved) moved · \(summary.skipped) skipped · "
                    + "\(summary.failed) failed · \(summary.total) planned",
                systemImage: summary.failed == 0 ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"
            )
            .foregroundStyle(summary.failed == 0 ? Color.green : Color.orange)
            if summary.wasCancelled {
                Text("Organization was cancelled. Completed moves were kept.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        } else {
            Label("No files needed organization.", systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
        }
    }

    private var actions: some View {
        HStack {
            Button("Review Remaining Moves", action: reviewRemaining)
                .pillActionButton()
                .disabled(service.isRunning || service.organizationItems.isEmpty)
            Button("Rescan", action: rescan)
                .pillActionButton()
                .help("Scan the folder again (⌘R)")
                .disabled(service.isRunning)
            Spacer()
            Button("Return Home", action: returnHome)
                .pillActionButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .help("Back to the home screen (↩ or ⇧⌘H)")
        }
    }
}

struct LocalMediaOrganizationRow: View {
    let item: LocalMediaOrganizationItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.isVideo ? "film.fill" : "photo.fill")
                .foregroundStyle(item.isVideo ? .purple : .blue)
                .frame(width: 20)
                .localMediaRowAnchor()

            VStack(alignment: .leading, spacing: 5) {
                Text(item.sourceRelativePath)
                    .font(.callout.monospaced())
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 6) {
                    Image(systemName: "arrow.turn.down.right")
                    Text(item.destinationRelativePath)
                        .foregroundStyle(.green)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .font(.caption.monospaced())
                Text(
                    "\(item.proposedDate.formatted(date: .abbreviated, time: .omitted)) "
                        + "from \(item.proposedSource.label)"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                if item.destinationWasRenamed {
                    Label("Filename adjusted to avoid an existing file", systemImage: "doc.on.doc")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.04))
        }
    }
}

struct FileDateRepairRow: View {
    let item: FileDateRepairItem
    let isRepaired: Bool
    let didFail: Bool
    let failureMessage: String?
    @State private var isExpanded = false

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                isExpanded.toggle()
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 10)
                        .localMediaRowAnchor()
                    statusIcon
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.relativePath)
                            .font(.callout.monospaced())
                            .lineLimit(1)
                            .truncationMode(.middle)
                        HStack(spacing: 6) {
                            Text(format(item.newestDisagreeingDate))
                                .strikethrough()
                            Image(systemName: "arrow.right")
                            Text(format(item.proposedDate))
                                .foregroundStyle(.green)
                            Text("from \(item.proposedSource.label)")
                                .foregroundStyle(.secondary)
                        }
                        .font(.caption.monospacedDigit())
                    }
                    Spacer(minLength: 0)
                }

                if isExpanded {
                    VStack(alignment: .leading, spacing: 5) {
                        if let failureMessage {
                            Text(failureMessage)
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(item.evidence) { evidence in
                            HStack {
                                Text(evidence.source.label)
                                Spacer()
                                Text(format(evidence.date))
                                    .monospacedDigit()
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.leading, 40)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.04))
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        if isRepaired {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else if didFail {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.orange)
        } else {
            Image(systemName: "calendar.badge.exclamationmark")
                .foregroundStyle(.blue)
        }
    }

    private func format(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .standard)
    }
}
