import SwiftUI

/// Settings → External Drive: the two saved folders of Move to External Drive.
struct ExternalDriveSettings: View {
    @Environment(AppState.self) private var appState
    @State private var source = ExternalDriveFolderResolution.notChosen
    @State private var drive = ExternalDriveFolderResolution.notChosen

    var body: some View {
        PageHeader(.externalDrive, "External Drive", "The two folders used by Move to External Drive.")
        RowGroup(
            "Folders",
            footer: "Files move to the same relative path on the drive. "
                + "Originals go to the Trash only after the copy is verified."
        ) {
            folderRow("Source folder", source, role: .source)
            folderRow("Drive folder", drive, role: .destination)
        }
        // Bookmarks resolve here, not in `body`: resolving can re-store a stale bookmark.
        .onAppear(perform: reload)
    }

    private func folderRow(
        _ title: String, _ folder: ExternalDriveFolderResolution, role: ExternalDriveFolderRole
    ) -> some View {
        GroupRow(title, subtitle: folder.path.map(AppText.path) ?? "Not chosen", minHeight: 50) {
            switch (folder, role) {
            case (.resolved, .destination): StatusLabel("Connected", glyph: .checkmark, color: Palette.green)
            case (.unavailable, .destination):
                StatusLabel("Not connected", glyph: .warning, color: Palette.orange)
            case (.unavailable, .source):
                StatusLabel("Not found", glyph: .warning, color: Palette.orange)
            case (.resolved, .source), (.notChosen, _): EmptyView()
            }
            Button("Choose…") {
                if appState.chooseExternalDriveFolder(role) { reload() }
            }
            .buttonStyle(.small)
            .accessibilityLabel("Choose \(title.lowercased())")
        }
    }

    private func reload() {
        source = AppSettings.resolveExternalDriveFolder(.source)
        drive = AppSettings.resolveExternalDriveFolder(.destination)
    }
}
