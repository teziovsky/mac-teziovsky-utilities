import AppKit
import SwiftUI

struct LocalPhotosModeView: View {
    @Environment(AppState.self) private var appState
    @State private var filter = ""

    var service: LocalPhotosService

    private static let topID = "local-photos-top"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content
            }
            .onChange(of: service.workflowStep) { _, _ in
                // Each step's buttons sit at the top of its card; bring them into view.
                withAnimation(.smooth(duration: 0.25)) {
                    proxy.scrollTo(Self.topID, anchor: .top)
                }
            }
        }
        .navigationTitle(AppBranding.localPhotosModeTitle)
        // The content's large header names the workflow, like Reminders' list title; the
        // window keeps the title for the Window menu and Mission Control.
        .toolbar(removing: .title)
        .searchable(text: $filter, placement: .toolbar, prompt: "Filter files")
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    appState.run(.home)
                } label: {
                    Label("Home", systemImage: "house")
                }
                .help("Back to the home screen (⇧⌘H)")
            }
        }
        .onDisappear {
            if !service.isRunning {
                service.reset()
            }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
                .id(Self.topID)
            folderCard
            // On the Convert step, replacing shows its progress and Cancel in its own section.
            if service.isRunning, !(service.isReplacing && service.workflowStep == .convert) {
                progressCard
            }
            if service.directory != nil, !service.isScanning {
                if service.lastScanCompleted {
                    workflowSteps
                    switch service.workflowStep {
                    case .convert:
                        conversionCard
                    case .repair:
                        resultsCard
                    case .organize:
                        organizationCard
                    case .complete:
                        completionCard
                    }
                } else {
                    LocalMediaIncompleteScanCard(
                        message: service.cancellationMessage
                            ?? "The folder could not be scanned completely. Check the issues below and rescan.",
                        rescan: rescan
                    )
                }
            }
            if !service.failures.isEmpty {
                failuresCard
            }
        }
        .padding(24)
        .frame(maxWidth: 1_000, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(AppBranding.localPhotosModeTitle)
                .font(.largeTitle.bold())
            Text(AppBranding.localPhotosModeSubtitle)
                .font(.body)
                .foregroundStyle(.secondary)
            Text("Every change is previewed before anything moves. Videos go under YYYY/_Filmy.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var folderCard: some View {
        GlassCard {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Media folder")
                        .font(.headline)
                    if let directory = service.directory {
                        Text(directory.path)
                            .font(.callout.monospaced())
                            .foregroundStyle(Color.green.opacity(0.9))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else {
                        Text("Choose a folder to scan recursively. Nothing changes during the scan.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 12)
                Button(service.directory == nil ? "Choose & Scan…" : "Change & Rescan…") {
                    appState.run(.openFolder)
                }
                .pillActionButton(prominent: service.directory == nil)
                .help("Choose a media folder and scan it (⌘O)")
            }
        }
    }

    private var progressCard: some View {
        let activeProgress: FileDateRepairProgress
        if service.isConverting {
            activeProgress = service.conversionProgress
        } else if service.isOrganizing {
            activeProgress = service.organizationProgress
        } else if service.isReplacing {
            activeProgress = service.replacementProgress
        } else {
            activeProgress = service.progress
        }
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(progressTitle)
                        .font(.headline)
                    Spacer()
                    Text("\(activeProgress.processed) of \(activeProgress.total)")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: activeProgress.fraction)
                Text(activeProgress.currentPath)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Button(service.cancellationMessage == nil ? "Cancel" : "Cancelling…", role: .cancel) {
                    service.cancel()
                }
                .pillActionButton()
                .disabled(service.cancellationMessage != nil)
            }
        }
    }

    private var progressTitle: String {
        if service.isScanning { return "Scanning media" }
        if service.isConverting { return "Converting media" }
        if service.isRepairing { return "Repairing dates" }
        if service.isReplacing { return "Replacing originals" }
        return "Organizing files"
    }

    private var workflowSteps: some View {
        HStack(spacing: 10) {
            ForEach(LocalPhotosWorkflowStep.allCases, id: \.rawValue) { item in
                let isReached = item.rawValue <= service.workflowStep.rawValue
                HStack(spacing: 7) {
                    Text("\(item.rawValue + 1)")
                        .font(.caption.bold())
                        .frame(width: 22, height: 22)
                        .background(isReached ? Color.accentColor : Color.secondary.opacity(0.18), in: Circle())
                        .foregroundStyle(isReached ? Color.white : Color.secondary)
                    Text(item.title)
                        .font(.callout.weight(item == service.workflowStep ? .semibold : .regular))
                        .foregroundStyle(item == service.workflowStep ? .primary : .secondary)
                }
                // The connecting lines give up width first, so the titles stay on one line.
                .fixedSize()
                if item != LocalPhotosWorkflowStep.allCases.last {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.22))
                        .frame(height: 1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var resultsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 16) {
                resultSummary
                repairNavigation

                if !service.items.isEmpty {
                    Divider()
                    chunkControls
                    LocalMediaTreeList(
                        service: service,
                        items: service.items,
                        path: \.relativePath,
                        filter: filter,
                        step: .repair
                    ) { item in
                        let didFail = service.attemptedIDs.contains(item.id)
                            && !service.repairedIDs.contains(item.id)
                        LocalMediaSelectableRow(
                            service: service,
                            path: item.relativePath,
                            fileURL: item.fileURL,
                            step: .repair
                        ) {
                            FileDateRepairRow(
                                item: item,
                                isRepaired: service.repairedIDs.contains(item.id),
                                didFail: didFail,
                                failureMessage: didFail ? service.failureMessage(for: item.id) : nil
                            )
                        }
                    }
                }
            }
        }
    }

    private var repairNavigation: some View {
        HStack {
            Button("Back to Conversion Preview") {
                appState.run(.back)
            }
            .pillActionButton()
            .help("Back to the conversion preview (⌘[ or Esc)")
            Text("Continue when the date-repair preview has been reviewed.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Continue to Organize Preview") {
                service.workflowStep = .organize
            }
            .pillActionButton(prominent: true)
            .keyboardShortcut(.defaultAction)
            .help("Continue to the organize preview (↩)")
            .disabled(service.isRunning)
        }
    }

    private var conversionCard: some View {
        LocalMediaConversionPreviewCard(
            service: service,
            filter: filter,
            continueWithoutConversion: { service.workflowStep = .repair }
        )
    }

    @ViewBuilder
    private var resultSummary: some View {
        let remaining = service.pendingItems.count
        VStack(alignment: .leading, spacing: 5) {
            Text("Scan results")
                .font(.headline)
            Text(
                "\(service.scannedFileCount) supported files scanned · "
                    + "\(service.items.count) need repair · "
                    + "\(service.repairedIDs.count) repaired · \(remaining) remaining"
            )
            .font(.callout)
            .foregroundStyle(.secondary)

            if let cancellationMessage = service.cancellationMessage {
                Label(cancellationMessage, systemImage: "stop.circle.fill")
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            } else if service.items.isEmpty {
                Label("No incorrect dates found.", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .padding(.top, 4)
            } else if remaining == 0 {
                Label("All chunks have been processed.", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                    .padding(.top, 4)
            }
        }
    }

}

extension LocalPhotosModeView {
    private var chunkControls: some View {
        HStack(spacing: 12) {
            Picker("Chunk size", selection: serviceBinding(\.chunkSize)) {
                Text("25").tag(25)
                Text("100").tag(100)
                Text("250").tag(250)
                Text("500").tag(500)
            }
            .pickerStyle(.menu)
            .frame(width: 180)

            Text("Next chunk: \(service.currentChunk.count) files")
                .font(.callout)
                .foregroundStyle(.secondary)

            Spacer()

            if !service.repairedIDs.isEmpty {
                Button("Clear Processed") {
                    service.clearProcessed()
                }
                .pillActionButton()
                .disabled(service.isRunning)
                .help("Remove successfully repaired files from the list")
            }

            Button("Fix Current Chunk") {
                service.repairCurrentChunk()
            }
            .pillActionButton()
            .disabled(service.currentChunk.isEmpty || service.isRunning)

            Button("Fix All (\(service.pendingItems.count))") {
                service.repairAll()
            }
            .pillActionButton(prominent: true)
            .disabled(service.pendingItems.isEmpty || service.isRunning)
            .help("Repair every remaining file without using chunks")
        }
    }

    private var organizationCard: some View {
        LocalMediaOrganizationPreviewCard(
            service: service,
            filter: filter,
            goBack: { appState.run(.back) },
            finish: { service.workflowStep = .complete }
        )
    }

    private var completionCard: some View {
        LocalMediaCompletionCard(
            service: service,
            reviewRemaining: { service.workflowStep = .organize },
            rescan: rescan,
            returnHome: { appState.run(.home) }
        )
    }

    private var failuresCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Label("\(service.failures.count) issues", systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                    .foregroundStyle(.orange)
                ForEach(service.failures.prefix(50)) { failure in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(failure.relativePath)
                            .font(.caption.monospaced())
                            .lineLimit(1)
                        Text(failure.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if service.failures.count > 50 {
                    Text("And \(service.failures.count - 50) more…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func serviceBinding<Value>(_ keyPath: ReferenceWritableKeyPath<LocalPhotosService, Value>) -> Binding<Value> {
        Binding(
            get: { service[keyPath: keyPath] },
            set: { service[keyPath: keyPath] = $0 }
        )
    }

    private func rescan() {
        appState.run(.refresh)
    }
}
