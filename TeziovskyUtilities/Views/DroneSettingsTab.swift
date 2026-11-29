import SwiftUI

struct DroneSettingsTab: View {
    @Binding var compressedSuffix: String
    @Binding var rawDirectoryName: String
    @Binding var exportDirectoryName: String
    @Binding var verticalDirectoryName: String
    @Binding var horizontalDirectoryName: String
    @Binding var handBrakeCLIPath: String
    @Binding var resolveAppPath: String
    @Binding var handBrakeOutputExtension: String
    @Binding var keepRawAfterFinalize: Bool
    @Binding var preserveOrientationOnFlatten: Bool

    var body: some View {
        Form {
            Section("External tools") {
                ToolPathField(
                    title: "HandBrakeCLI",
                    path: $handBrakeCLIPath,
                    kind: .commandLineTool,
                    status: DroneToolPaths.handBrakeStatus(configuredPath: handBrakeCLIPath),
                    missingHint: "Install it with “brew install handbrake” or download HandBrakeCLI from handbrake.fr."
                )
                ToolPathField(
                    title: "DaVinci Resolve",
                    path: $resolveAppPath,
                    kind: .application,
                    status: DroneToolPaths.resolveStatus(configuredPath: resolveAppPath),
                    missingHint: "Choose the app if it is installed outside /Applications."
                )
            }

            Section {
                TextField("Compressed suffix", text: $compressedSuffix)
                    .help("Suffix added to HandBrake outputs; removed during finalize.")
                Picker("Output extension", selection: $handBrakeOutputExtension) {
                    ForEach(DroneFinalizeConfig.supportedOutputExtensions, id: \.self) { fileExtension in
                        Text(".\(fileExtension)").tag(fileExtension)
                    }
                }
                .pickerStyle(.menu)
                .help("Container extension for HandBrake outputs.")
            } header: {
                Text("Compressed files")
            } footer: {
                Text("Defaults: _COMPRESSED, mp4")
            }

            Section {
                TextField("Raw folder name", text: $rawDirectoryName)
                TextField("Export folder name", text: $exportDirectoryName)
                TextField("Vertical subfolder", text: $verticalDirectoryName)
                TextField("Horizontal subfolder", text: $horizontalDirectoryName)
                Toggle("Keep raw/ after finalize", isOn: $keepRawAfterFinalize)
                Toggle("Preserve vertical/horizontal after flatten", isOn: $preserveOrientationOnFlatten)
            } header: {
                Text("Project folders")
            } footer: {
                Text("Defaults: raw, export, vertical, horizontal")
            }
        }
        .formStyle(.grouped)
    }
}
