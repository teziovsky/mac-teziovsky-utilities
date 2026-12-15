import SwiftUI

/// Check layout: the folders a project needs and can have.
struct DroneLayoutStep: View {
    var workflow: DroneWorkflowCoordinator
    let path: String
    let changeFolder: () -> Void

    private var config: DroneFinalizeConfig { workflow.config }
    private var folders: [DroneLayoutFolder] { workflow.validationResult?.folders ?? [] }

    var body: some View {
        StepHeader("Check layout", "The project needs “\(config.rawDirectoryName)” and "
            + "“\(config.exportDirectoryName)”. “\(config.verticalDirectoryName)” and "
            + "“\(config.horizontalDirectoryName)” are optional.")
        RowGroup { FolderRow(path: path, change: changeFolder) }
        RowGroup("Folders") {
            ForEach(folders, content: folderRow)
        } accessory: {
            if workflow.validationResult?.canContinue == true, folders.contains(where: { $0.state != .found }) {
                Button("Create Missing Folders", action: workflow.createMissingOrientationDirectories)
                    .buttonStyle(.small)
            }
        }
        // Missing folders are in the list above; this is about the ones that don't match.
        if workflow.validationResult?.canContinue == true {
            let messages = workflow.validationResult?.messages ?? []
            if !messages.isEmpty {
                RowGroup(AppText.count(messages.count, "issue")) {
                    ForEach(messages, id: \.self) { IssueRow(path: "", message: $0) }
                }
            }
            if let error = workflow.previewError {
                RowGroup("1 issue") { IssueRow(path: "", message: error) }
            }
        }
    }

    private func folderRow(_ folder: DroneLayoutFolder) -> some View {
        GroupRow(folder.path) {
            RowIcon(.folder, color: folder.state == .found ? Palette.accent : Palette.secondary)
        } trailing: {
            switch folder.state {
            case .found: StatusLabel("Found", glyph: .checkmark, color: Palette.green)
            case .missing: StatusLabel("Missing", glyph: .warning, color: Palette.orange)
            case .missingOptional: RowValue("Missing, optional")
            }
        }
    }
}

/// Edit in Resolve: what has to be done outside the app.
struct DroneResolveStep: View {
    let config: DroneFinalizeConfig
    let path: String
    let resolveIsMissing: Bool
    let changeFolder: () -> Void
    let locateResolve: () -> Void

    var body: some View {
        StepHeader("Edit in DaVinci Resolve", "Cut, grade and export into “\(config.exportDirectoryName)”. "
            + "Come back when the exports are ready to compress.")
        RowGroup { FolderRow(path: path, change: changeFolder) }
        if resolveIsMissing {
            RowGroup {
                GroupRow("DaVinci Resolve") {
                    StatusLabel("Not found", glyph: .warning, color: Palette.orange)
                    Button("Locate…", action: locateResolve)
                        .buttonStyle(.small)
                }
            }
        }
        RowGroup("Before you continue") {
            GroupRow("Raw footage is in “\(config.rawDirectoryName)”", leading: RowIcon(.folder))
            GroupRow("Scenes are cut and graded in DaVinci Resolve", leading: RowIcon(.film))
            GroupRow("Exports are saved into “\(config.exportDirectoryName)”", leading: RowIcon(.folder))
        }
    }
}

/// Scan exports: the ones without a compressed copy.
struct DroneScanStep: View {
    let exports: [DroneUncompressedExport]
    let path: String
    let changeFolder: () -> Void

    var body: some View {
        StepHeader("Scan exports", exports.isEmpty
            ? "Every export already has a compressed copy. Continue to merge their dates."
            : "These exports have no compressed copy in the same folder yet.")
        RowGroup { FolderRow(path: path, change: changeFolder) }
        if !exports.isEmpty {
            LazyRowGroup("\(AppText.count(exports.count, "export")) to compress", items: exports) { export in
                GroupRow(export.fileName, subtitle: export.orientationFolder, minHeight: 50) {
                    RowIcon(.film)
                } trailing: {
                    RowValue(AppText.size(export.fileSizeBytes))
                }
            }
        }
    }
}

/// Pick a preset: how HandBrake compresses the exports, and what the copies are called.
struct DronePresetStep: View {
    var workflow: DroneWorkflowCoordinator
    let path: String
    let changeFolder: () -> Void
    let changeSettings: () -> Void

    private var loader: HandBrakePresetLoader { workflow.presetLoader }

    var body: some View {
        let config = workflow.config
        StepHeader("Pick a preset", "The HandBrake preset used for every export in this project.")
        RowGroup { FolderRow(path: path, change: changeFolder) }
        RowGroup("Compression") {
            GroupRow("HandBrake preset") {
                if loader.isLoading {
                    ProgressView()
                        .controlSize(.small)
                } else if !loader.presets.isEmpty {
                    ValueMenu(
                        label: "HandBrake preset",
                        selection: Binding(get: { workflow.selectedPreset }, set: workflow.selectPreset),
                        options: loader.presets
                    ) { $0.isEmpty ? "Select a preset" : $0 }
                } else {
                    StatusLabel("No presets", glyph: .warning, color: Palette.orange)
                }
            }
            GroupRow("Output") {
                RowValue(".\(config.normalizedOutputExtension) with the suffix \(config.normalizedSuffix)")
                Button("Change…", action: changeSettings)
                    .buttonStyle(.small)
            }
        }
        if let error = loader.errorMessage {
            RowGroup("1 issue") {
                GroupRow(Text(error), minHeight: 50) {
                    RowIcon(.warning, color: Palette.orange)
                } trailing: {
                    Button("Locate…", action: changeSettings)
                        .buttonStyle(.small)
                }
            }
        }
    }
}

/// Compress: each export's progress.
struct DroneCompressStep: View {
    var workflow: DroneWorkflowCoordinator
    let path: String

    private var session: HandBrakeCompressionSession { workflow.compressionSession }

    var body: some View {
        let exports = workflow.uncompressedExports
        let states = DroneText.compressionStates(
            exports: exports, progress: session.progress, failures: session.failures
        )
        let failed = session.failures.count
        if session.isRunning {
            StepHeader(
                "Compressing exports", "\(workflow.selectedPreset). Cancelling discards only the unfinished file."
            )
        } else if failed > 0 {
            StepHeader("Some exports were not compressed",
                       "Their originals are unchanged. Try again, or continue with the ones that worked.")
        } else {
            StepHeader("Exports compressed", "Continue to merge their dates.")
        }
        RowGroup { FolderRow(path: path) }
        RowGroup("\(session.progress?.completed ?? 0) of \(exports.count) complete") {
            ForEach(Array(zip(exports, states)), id: \.0.id) { export, state in
                DroneCompressRow(export: export, state: state)
            }
        }
    }
}

private struct DroneCompressRow: View {
    let export: DroneUncompressedExport
    let state: DroneText.CompressionState

    var body: some View {
        switch state {
        case .waiting:
            GroupRow(export.fileName, subtitle: "Waiting", minHeight: 50) {
                RowIcon(.film, color: Palette.secondary)
            } trailing: {
                RowValue(AppText.size(export.fileSizeBytes))
            }
        case let .running(fraction, text):
            HStack(alignment: .top, spacing: 11) {
                RowIcon(.film)
                VStack(spacing: 7) {
                    HStack {
                        Text(export.fileName)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        RowValue(text)
                    }
                    .frame(minHeight: 18)
                    ProgressView(value: fraction)
                        .progressViewStyle(.bar)
                        .accessibilityLabel(export.fileName)
                }
            }
            .font(.system(size: 13))
            .padding(.horizontal, 14)
            .padding(.vertical, 12.5)
        case .done:
            GroupRow(export.fileName, subtitle: "Compressed", minHeight: 50) {
                RowIcon(.film)
            } trailing: {
                StatusLabel("Done", glyph: .checkmark, color: Palette.green)
            }
        case let .failed(message):
            IssueRow(path: export.fileName, message: message)
        }
    }
}
