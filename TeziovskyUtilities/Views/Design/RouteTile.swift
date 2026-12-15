import SwiftUI

/// A workflow's icon on its colored rounded tile, as in System Settings.
struct RouteTile: View {
    let route: AppRoute
    var size: CGFloat = 22

    var body: some View {
        GlyphIcon(glyph: route.glyph, size: size * 0.66, lineWidth: 2)
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(route.tileColor, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

extension AppRoute {
    var glyph: Glyph {
        switch self {
        case .home: .house
        case .photos: .photo
        case .localPhotos: .folder
        case .externalDrive: .drive
        case .drone: .drone
        }
    }

    fileprivate var tileColor: Color {
        switch self {
        case .home: Color(red: 0x1F / 255, green: 0x9B / 255, blue: 0xB3 / 255)
        case .photos: Color(red: 0xE8 / 255, green: 0x86 / 255, blue: 0x0C / 255)
        case .localPhotos: Color(red: 0x0A / 255, green: 0x7C / 255, blue: 0xF0 / 255)
        case .externalDrive: Color(red: 0x85 / 255, green: 0x85 / 255, blue: 0x8C / 255)
        case .drone: Color(red: 0x5E / 255, green: 0x5C / 255, blue: 0xE6 / 255)
        }
    }
}
