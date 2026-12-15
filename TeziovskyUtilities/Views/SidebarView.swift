import SwiftUI

/// Home and the workflows, then the open workflow's steps, or the albums of Export iCloud Photos.
struct SidebarView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(AppRoute.sidebar, id: \.self) { route in
                    // With steps or albums below, the highlight sits on the open one of those.
                    SidebarRow(isSelected: route == appState.route && route == .home) {
                        appState.run(.openWorkflow(route))
                    } label: {
                        RouteTile(route: route)
                        Text(route.title)
                            .fontWeight(route == appState.route && route != .home ? .semibold : .regular)
                    }
                    .accessibilityAddTraits(route == appState.route ? .isSelected : [])
                }
                if let steps = appState.workflowSteps {
                    SidebarSteps(steps: steps)
                } else if appState.route == .photos {
                    SidebarAlbums()
                }
            }
            .padding(.horizontal, 9)
            .padding(.bottom, 9)
        }
        .scrollBounceBehavior(.basedOnSize)
        .font(.system(size: 13))
        .foregroundStyle(Palette.text)
    }
}

extension View {
    /// The floating rounded panel of a sidebar.
    func sidebarPanel(width: CGFloat) -> some View {
        modifier(SidebarPanel(width: width))
    }
}

private struct SidebarPanel: ViewModifier {
    private static let inset: CGFloat = 8
    let width: CGFloat

    func body(content: Content) -> some View {
        if #available(macOS 27, *) {
            // macOS 27 draws sidebars edge to edge; the panel brings back the floating one of macOS 26.
            content
                // The rows start closer to the window buttons than below a native title bar.
                .padding(.top, -3)
                .padding(.horizontal, Self.inset)
                .toolbar(removing: .sidebarToggle)
                .background {
                    ZStack {
                        Palette.window
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Palette.sidebar)
                            .strokeBorder(Palette.sidebarBorder)
                            .shadow(color: .black.opacity(0.2), radius: 10, y: 6)
                            .padding(Self.inset)
                    }
                    .ignoresSafeArea()
                }
                .navigationSplitViewColumnWidth(width + 2 * Self.inset)
        } else {
            content
                .toolbar(removing: .sidebarToggle)
                .navigationSplitViewColumnWidth(width)
        }
    }
}

/// An empty toolbar item: a window without buttons keeps the tall title bar.
struct TitleBarHeightItem: ToolbarContent {
    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityHidden(true)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}

struct SidebarHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Palette.secondary)
            .frame(height: 18)
            .padding(.top, 14)
            .padding(.bottom, 5)
            .padding(.horizontal, 9)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A full-width sidebar button; the open one is highlighted in a neutral gray.
struct SidebarRow<Label: View>: View {
    var isSelected = false
    var height: CGFloat = 32
    var spacing: CGFloat = 9
    let action: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Button(action: action) {
            HStack(spacing: spacing) {
                label
            }
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .leading)
            .background(isSelected ? Palette.selection : .clear, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct SidebarSteps: View {
    @Environment(AppState.self) private var appState
    let steps: WorkflowSteps

    var body: some View {
        SidebarHeader(title: "Steps")
        ForEach(steps.items) { step in
            SidebarRow(isSelected: step.state == .current, height: 30, spacing: 10) {
                appState.run(.openStep(step.index))
            } label: {
                marker(step)
                Text(step.title)
                    .fontWeight(step.state == .current ? .semibold : .regular)
                    .foregroundStyle(step.state == .upcoming ? Palette.secondary : Palette.text)
            }
            .accessibilityLabel("Step \(step.number), \(step.title)")
            .accessibilityValue(step.state == .done ? "Done" : step.state == .current ? "Current" : "Not started")
            .accessibilityAddTraits(step.state == .current ? .isSelected : [])
        }
    }

    private func marker(_ step: WorkflowSteps.Item) -> some View {
        Group {
            switch step.state {
            case .done:
                GlyphIcon(glyph: .checkmark, size: 15, lineWidth: 2.6)
                    .foregroundStyle(Palette.green)
            case .current:
                Text("\(step.number)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(Palette.fill, in: Circle())
            case .upcoming:
                Text("\(step.number)")
                    .font(.system(size: 11))
                    .foregroundStyle(Palette.secondary)
                    .frame(width: 20, height: 20)
                    .overlay { Circle().strokeBorder(Palette.off) }
            }
        }
        .frame(width: 20, height: 20)
        .accessibilityHidden(true)
    }
}

/// The albums still to organize. Arrow keys and typing the start of a name move the selection,
/// as in a native list.
private struct SidebarAlbums: View {
    @Environment(AppState.self) private var appState
    @FocusState private var isFocused: Bool
    @State private var typed = ""
    @State private var lastTypedAt = Date.distantPast

    var body: some View {
        let photos = appState.photosService
        if photos.canAccessLibrary, !appState.selectableAlbums.isEmpty {
            SidebarHeader(title: "Albums")
            VStack(spacing: 2) {
                ForEach(appState.selectableAlbums, content: row)
            }
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onKeyPress(.downArrow) { move(by: 1) }
            .onKeyPress(.upArrow) { move(by: -1) }
            .onKeyPress(characters: .alphanumerics, action: selectTyped)
        }
        if photos.canAccessLibrary, photos.isLoadingAlbums {
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
        }
        if let error = photos.errorMessage {
            Text(error)
                .font(.system(size: 12))
                .foregroundStyle(Palette.red)
                .fixedSize(horizontal: false, vertical: true)
                .padding(9)
        }
    }

    private func row(_ album: PhotoAlbum) -> some View {
        let isSelected = appState.selectedAlbum?.id == album.id
        return SidebarRow(isSelected: isSelected, height: 30, spacing: 10) {
            isFocused = true
            select(album)
        } label: {
            GlyphIcon(glyph: .photo, size: 17)
                .foregroundStyle(Palette.accent)
            Text(album.name)
            Spacer(minLength: 4)
            Text(AppText.number(album.mediaCount))
                .font(.system(size: 12))
                .foregroundStyle(Palette.secondary)
                .monospacedDigit()
        }
        .help(album.mediaSummary)
        .accessibilityLabel(album.name)
        .accessibilityValue(album.mediaSummary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func select(_ album: PhotoAlbum) {
        guard album.id != appState.selectedAlbum?.id else { return }
        appState.selectAlbumFromSidebar(album)
    }

    private func move(by offset: Int) -> KeyPress.Result {
        let albums = appState.selectableAlbums
        let current = albums.firstIndex { $0.id == appState.selectedAlbum?.id }
        let next = current.map { $0 + offset } ?? 0
        if albums.indices.contains(next) { select(albums[next]) }
        return .handled
    }

    private func selectTyped(_ press: KeyPress) -> KeyPress.Result {
        let now = Date()
        typed = now.timeIntervalSince(lastTypedAt) < 1 ? typed + press.characters : press.characters
        lastTypedAt = now
        let match = appState.selectableAlbums.first {
            $0.name.range(of: typed, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil
        }
        if let match { select(match) }
        return .handled
    }
}
