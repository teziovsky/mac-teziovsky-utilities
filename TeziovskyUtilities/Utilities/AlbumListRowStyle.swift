import AppKit
import SwiftUI

enum AlbumListRowStyle {
    // MARK: - Settings rows (two-line, no icon)

    static let cornerRadius: CGFloat = 6
    static let horizontalPadding: CGFloat = 10
    static let verticalPadding: CGFloat = 8
    static let labelSpacing: CGFloat = 4

    static let nameFont: Font = .system(size: 15, weight: .medium)
    static let detailFont: Font = .system(size: 13)
    static let toolbarTitleFont: Font = .system(size: 17, weight: .semibold)
    static let navigationAlbumTitleFont: Font = .system(size: 15, weight: .semibold)
    static let navigationAlbumDetailFont: Font = .system(size: 12)

    static var hoverFill: Color {
        Color(nsColor: .quaternarySystemFill)
    }

    // MARK: - Sidebar

    static let sidebarIconName = "rectangle.stack"
}

/// Settings: album name and media summary (no icon).
struct AlbumListRowLabels: View {
    let album: PhotoAlbum

    var body: some View {
        VStack(alignment: .leading, spacing: AlbumListRowStyle.labelSpacing) {
            Text(album.name)
                .font(AlbumListRowStyle.nameFont)
                .lineLimit(1)
                .foregroundStyle(.primary)
            Text(album.mediaSummary)
                .font(AlbumListRowStyle.detailFont)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// Pads the row and defines hit testing to match the hover/selection background (Settings).
    func albumListRowChrome(backgroundFill: Color) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AlbumListRowStyle.horizontalPadding)
            .padding(.vertical, AlbumListRowStyle.verticalPadding)
            .background {
                RoundedRectangle(cornerRadius: AlbumListRowStyle.cornerRadius)
                    .fill(backgroundFill)
            }
            .contentShape(RoundedRectangle(cornerRadius: AlbumListRowStyle.cornerRadius))
    }

    /// Applies a Liquid Glass surface.
    func liquidGlassCard(cornerRadius: CGFloat = 16, interactive: Bool = false) -> some View {
        glassEffect(
            interactive ? .regular.interactive() : .regular,
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
    }
}

extension View {
    /// A rounded "pill" action button in the Liquid Glass style, complete with the system
    /// focus ring.
    @ViewBuilder
    func pillActionButton(prominent: Bool = false) -> some View {
        if prominent {
            buttonStyle(.glassProminent)
                .controlSize(.large)
                .buttonBorderShape(.capsule)
        } else {
            buttonStyle(.glass)
                .controlSize(.large)
                .buttonBorderShape(.capsule)
        }
    }
}

/// A content card rendered with a Liquid Glass surface, matching the app's glass look.
struct GlassCard<Content: View>: View {
    var title: String?
    var cornerRadius: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title)
                    .font(.headline)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .liquidGlassCard(cornerRadius: cornerRadius)
    }
}
