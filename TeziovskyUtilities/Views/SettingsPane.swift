import SwiftUI

/// The panes of the Settings window, in sidebar order.
enum SettingsPane: String, CaseIterable, Identifiable {
    case photos
    case localMedia
    case externalDrive
    case drone

    var id: Self { self }

    var title: String {
        switch self {
        case .photos: return "Photos"
        case .localMedia: return "Local Media"
        case .externalDrive: return "External Drive"
        case .drone: return "Drone"
        }
    }

    var systemImage: String {
        switch self {
        case .photos: return "photo.on.rectangle.angled"
        case .localMedia: return "folder.fill"
        case .externalDrive: return "externaldrive.fill"
        case .drone: return "airplane"
        }
    }

    /// The icon tile's color, like the colored tiles in System Settings' sidebar.
    var tint: Color {
        switch self {
        case .photos: return .orange
        case .localMedia: return .blue
        case .externalDrive: return .gray
        case .drone: return .indigo
        }
    }
}

/// A System Settings–style sidebar row: a white glyph on a colored rounded tile, then the name.
struct SettingsPaneLabel: View {
    let pane: SettingsPane

    var body: some View {
        Label {
            Text(pane.title)
        } icon: {
            Image(systemName: pane.systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(pane.tint.gradient, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
    }
}
