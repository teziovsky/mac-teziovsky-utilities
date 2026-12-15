import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Settings → Drone: the tools, names and folders used to finalize a project.
struct DroneSettings: View {
    private static let rowHeight: CGFloat = 38

    @State private var handBrakePath = AppSettings.droneHandBrakeCLIPath
    @State private var resolvePath = AppSettings.droneResolveAppPath
    @State private var suffix = AppSettings.droneCompressedSuffix
    @State private var fileType = AppSettings.droneHandBrakeOutputExtension
    @State private var raw = AppSettings.droneRawDirectoryName
    @State private var export = AppSettings.droneExportDirectoryName
    @State private var vertical = AppSettings.droneVerticalDirectoryName
    @State private var horizontal = AppSettings.droneHorizontalDirectoryName
    @State private var keepsRaw = AppSettings.droneKeepRawAfterFinalize
    @State private var keepsOrientation = AppSettings.dronePreserveOrientationOnFlatten

    var body: some View {
        PageHeader(.drone, "Drone", "Tools, names and folders used to finalize a project.")
        RowGroup("External tools") {
            ToolRow(
                title: "HandBrakeCLI", path: $handBrakePath.saving { AppSettings.droneHandBrakeCLIPath = $0 },
                status: DroneToolPaths.handBrakeStatus(configuredPath: handBrakePath),
                missingHint: "Install it with “brew install handbrake” or locate it",
                startFolder: "/opt/homebrew/bin"
            )
            ToolRow(
                title: "DaVinci Resolve", path: $resolvePath.saving { AppSettings.droneResolveAppPath = $0 },
                status: DroneToolPaths.resolveStatus(configuredPath: resolvePath),
                missingHint: "Locate the app if it is installed outside Applications",
                startFolder: "/Applications", contentTypes: [.application]
            )
        }
        RowGroup("Compressed files") {
            GroupRow("Suffix", minHeight: Self.rowHeight) {
                SettingsField(label: "Suffix", text: $suffix.saving { AppSettings.droneCompressedSuffix = $0 })
            }
            .help("Added to the compressed copies and removed again when you clean up.")
            GroupRow("File type", minHeight: Self.rowHeight) {
                ValueMenu(
                    label: "File type", selection: $fileType.saving { AppSettings.droneHandBrakeOutputExtension = $0 },
                    options: DroneFinalizeConfig.supportedOutputExtensions
                ) { ".\($0)" }
            }
        }
        RowGroup("Project folders") {
            GroupRow("Raw and export", minHeight: Self.rowHeight) {
                SettingsField(
                    label: "Raw folder", text: $raw.saving { AppSettings.droneRawDirectoryName = $0 }, width: 70
                )
                SettingsField(
                    label: "Export folder", text: $export.saving { AppSettings.droneExportDirectoryName = $0 },
                    width: 70
                )
            }
            GroupRow("Vertical and horizontal", minHeight: Self.rowHeight) {
                SettingsField(
                    label: "Vertical folder", text: $vertical.saving { AppSettings.droneVerticalDirectoryName = $0 },
                    width: 70
                )
                SettingsField(
                    label: "Horizontal folder",
                    text: $horizontal.saving { AppSettings.droneHorizontalDirectoryName = $0 }, width: 80
                )
            }
            SettingsToggle(
                title: "Keep “\(raw)” after finalize", minHeight: Self.rowHeight,
                isOn: $keepsRaw.saving { AppSettings.droneKeepRawAfterFinalize = $0 }
            )
            SettingsToggle(
                title: "Keep \(vertical) and \(horizontal) after flatten", minHeight: Self.rowHeight,
                isOn: $keepsOrientation.saving { AppSettings.dronePreserveOrientationOnFlatten = $0 }
            )
        }
    }
}

/// An external tool: the binary or app that will be used, and a button to pick another one.
private struct ToolRow: View {
    let title: String
    @Binding var path: String
    let status: DroneToolStatus
    let missingHint: String
    let startFolder: String
    var contentTypes: [UTType] = []

    var body: some View {
        GroupRow(title, subtitle: subtitle, minHeight: 50) {
            if isFound {
                StatusLabel("Found", glyph: .checkmark, color: Palette.green)
            } else {
                StatusLabel("Not found", glyph: .warning, color: Palette.orange)
            }
            if !path.isEmpty {
                Button("Use Default") { path = "" }
                    .buttonStyle(.small)
                    .help("Forget the chosen path and look in the usual places")
            }
            Button(isFound ? "Change…" : "Locate…", action: choose)
                .buttonStyle(.small)
                .accessibilityLabel(isFound ? "Change \(title)" : "Locate \(title)")
        }
    }

    private var isFound: Bool {
        if case .notFound = status { false } else { true }
    }

    private var subtitle: String {
        switch status {
        case let .configured(url), let .autoDetected(url, configuredPathIsInvalid: false):
            AppText.path(url.path)
        case let .autoDetected(url, configuredPathIsInvalid: true):
            "The chosen path does not exist. Using \(AppText.path(url.path))"
        case .notFound(configuredPathIsInvalid: false):
            missingHint
        case .notFound(configuredPathIsInvalid: true):
            "The chosen path does not exist. \(missingHint)"
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = contentTypes
        panel.directoryURL = URL(fileURLWithPath: startFolder)
        panel.prompt = "Choose"
        panel.message = "Choose \(title)."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        path = url.path
    }
}
