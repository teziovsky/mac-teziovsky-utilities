import AppKit
import SwiftUI

/// The app's colors, each with a dark and a light value. Text and controls stay native where the
/// system color already matches; these cover the surfaces and the accents the screens share.
enum Palette {
    static let window = dynamic(dark: 0x1D1D20, light: 0xFFFFFF)
    static let sidebar = dynamic(dark: 0x2C2D33, light: 0xF1F3F7)
    static let sidebarBorder = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.16) : NSColor(white: 0, alpha: 0.10)
    })
    static let group = dynamic(dark: 0x29292D, light: 0xF3F3F6)
    static let sheet = dynamic(dark: 0x2B2B30, light: 0xFFFFFF)
    static let line = dynamic(dark: 0x3A3A40, light: 0xDFDFE5)
    static let text = dynamic(dark: 0xF3F3F6, light: 0x1C1C1F)
    static let secondary = dynamic(dark: 0xA9A9B2, light: 0x5F5F67)
    /// Icons and links.
    static let accent = dynamic(dark: 0x5CABFF, light: 0x005FCC)
    /// Prominent buttons, switches, progress and selection.
    static let fill = Color(nsColor: rgb(0x0A6FE0))
    static let danger = Color(nsColor: rgb(0xC9302C))
    static let green = dynamic(dark: 0x3DDC68, light: 0x1A7A36)
    static let orange = dynamic(dark: 0xFFB340, light: 0x9A5200)
    static let red = dynamic(dark: 0xFF7B72, light: 0xC22A22)
    /// Small buttons inside groups.
    static let control = dynamic(dark: 0x424249, light: 0xFFFFFF)
    static let controlBorder = dynamic(dark: 0x55555D, light: 0xCFCFD6)
    static let track = dynamic(dark: 0x45454C, light: 0xD5D5DC)
    /// Outlines of the numbers of steps that are still ahead.
    static let off = dynamic(dark: 0x5A5A62, light: 0xB9B9C2)
    /// The open row in a sidebar.
    static let selection = Color(nsColor: NSColor(name: nil) { appearance in
        isDark(appearance) ? NSColor(white: 1, alpha: 0.13) : NSColor(white: 0, alpha: 0.09)
    })

    private static func dynamic(dark: UInt32, light: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { rgb(isDark($0) ? dark : light) })
    }

    private static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1
        )
    }
}
