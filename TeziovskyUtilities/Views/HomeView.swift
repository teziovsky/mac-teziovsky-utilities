import AppKit
import SwiftUI

private enum HomeCardKind: Hashable {
    case photos
    case localPhotos
    case externalDrive
    case drone
}

/// Landing screen letting the user pick a workflow.
struct HomeView: View {
    @Environment(AppState.self) private var appState
    @FocusState private var focusedCard: HomeCardKind?
    @Namespace private var homeFocusScope
    @State private var cardsAcceptFocus = false

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                content
                    .padding(.horizontal, 32)
                    .padding(.vertical, 24)
                    // Centered while it fits the window; scrolls when it doesn't.
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear(perform: clearInitialFocus)
        .onChange(of: focusedCard) { _, newValue in
            guard !cardsAcceptFocus, newValue != nil else { return }
            clearInitialFocus()
        }
        .task {
            clearInitialFocus()
            try? await Task.sleep(for: .milliseconds(100))
            clearInitialFocus()
            cardsAcceptFocus = true
        }
    }

    private var content: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Text(AppBranding.appName)
                    .font(.system(size: 34, weight: .bold))
                    .multilineTextAlignment(.center)
                Text("Choose what you want to organize.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            HomeCardGrid {
                HomeModeCard(
                    kind: .photos,
                    title: AppBranding.photosModeTitle,
                    subtitle: AppBranding.photosModeSubtitle,
                    systemImage: AppBranding.photosModeIcon,
                    acceptsFocus: cardsAcceptFocus,
                    focus: $focusedCard
                ) {
                    appState.enterPhotosMode()
                }
                .prefersDefaultFocus(false, in: homeFocusScope)

                HomeModeCard(
                    kind: .localPhotos,
                    title: AppBranding.localPhotosModeTitle,
                    subtitle: AppBranding.localPhotosModeSubtitle,
                    systemImage: AppBranding.localPhotosModeIcon,
                    acceptsFocus: cardsAcceptFocus,
                    focus: $focusedCard
                ) {
                    appState.enterLocalPhotosMode()
                }
                .prefersDefaultFocus(false, in: homeFocusScope)

                HomeModeCard(
                    kind: .externalDrive,
                    title: AppBranding.externalDriveModeTitle,
                    subtitle: AppBranding.externalDriveModeSubtitle,
                    systemImage: AppBranding.externalDriveModeIcon,
                    acceptsFocus: cardsAcceptFocus,
                    focus: $focusedCard
                ) {
                    appState.enterExternalDriveMode()
                }
                .prefersDefaultFocus(false, in: homeFocusScope)

                HomeModeCard(
                    kind: .drone,
                    title: AppBranding.droneModeTitle,
                    subtitle: AppBranding.droneModeSubtitle,
                    systemImage: AppBranding.droneModeIcon,
                    acceptsFocus: cardsAcceptFocus,
                    focus: $focusedCard
                ) {
                    appState.enterDroneMode()
                }
                .prefersDefaultFocus(false, in: homeFocusScope)
            }
            .focusScope(homeFocusScope)
            .frame(maxWidth: 1_080)
        }
    }

    private func clearInitialFocus() {
        focusedCard = nil
        DispatchQueue.main.async {
            NSApp.keyWindow?.makeFirstResponder(nil)
        }
    }
}

/// Lays the workflow cards out in four, two or one column, whichever the width has room for.
/// Every card gets the height of the tallest one, so the "Open" links line up.
struct HomeCardGrid: Layout {
    private static let spacing: CGFloat = 24
    /// Fits the longest workflow title on one line inside the card's padding.
    private static let minimumCardWidth: CGFloat = 248
    private static let maximumCardWidth: CGFloat = 340

    /// Never three: the four cards would leave one alone in the second row.
    static func columnCount(forWidth width: CGFloat) -> Int {
        [4, 2].first { width >= gridWidth(columns: $0, cardWidth: minimumCardWidth) } ?? 1
    }

    private static func gridWidth(columns: Int, cardWidth: CGFloat) -> CGFloat {
        CGFloat(columns) * cardWidth + CGFloat(columns - 1) * spacing
    }

    private struct Metrics {
        let columns: Int
        let card: CGSize
        let size: CGSize
    }

    private func metrics(proposal: ProposedViewSize, subviews: Subviews) -> Metrics {
        let available = proposal.width ?? Self.gridWidth(columns: 4, cardWidth: Self.minimumCardWidth)
        let columns = Self.columnCount(forWidth: available)
        let gaps = CGFloat(columns - 1) * Self.spacing
        let width = min(max((available - gaps) / CGFloat(columns), 0), Self.maximumCardWidth)
        let height = subviews
            .map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
            .max() ?? 0
        let rows = (subviews.count + columns - 1) / columns
        return Metrics(
            columns: columns,
            card: CGSize(width: width, height: height),
            size: CGSize(
                width: Self.gridWidth(columns: columns, cardWidth: width),
                height: CGFloat(rows) * height + CGFloat(max(rows - 1, 0)) * Self.spacing
            )
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        metrics(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let metrics = metrics(proposal: proposal, subviews: subviews)
        for (index, subview) in subviews.enumerated() {
            let column = CGFloat(index % metrics.columns)
            let row = CGFloat(index / metrics.columns)
            subview.place(
                at: CGPoint(
                    x: bounds.minX + column * (metrics.card.width + Self.spacing),
                    y: bounds.minY + row * (metrics.card.height + Self.spacing)
                ),
                proposal: ProposedViewSize(metrics.card)
            )
        }
    }
}

private struct HomeModeCard: View {
    let kind: HomeCardKind
    let title: String
    let subtitle: String
    let systemImage: String
    let acceptsFocus: Bool
    var focus: FocusState<HomeCardKind?>.Binding
    let action: () -> Void

    @State private var isHovered = false

    private var isFocused: Bool { focus.wrappedValue == kind }
    private var isActive: Bool { isHovered || isFocused }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: 40))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                // Symbols differ in height; a fixed frame keeps every card's title on one line.
                .frame(height: 48, alignment: .bottomLeading)

            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.title2)
                    .bold()
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Text("Open")
                Image(systemName: "arrow.right")
            }
            .font(.callout.weight(.semibold))
            .foregroundStyle(.tint)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .liquidGlassCard(cornerRadius: 18, interactive: isActive)
        .overlay(ring)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .focusable(acceptsFocus, interactions: .activate)
        .focused(focus, equals: kind)
        .focusEffectDisabled()
        .onTapGesture(perform: action)
        .onKeyPress(.return) {
            action()
            return .handled
        }
        .onKeyPress(.space) {
            action()
            return .handled
        }
        .scaleEffect(isActive ? 1.02 : 1.0)
        .onHover { isHovered = $0 }
        .animation(.smooth(duration: 0.18), value: isActive)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
        .accessibilityAddTraits(.isButton)
    }

    private var ring: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(ringColor, lineWidth: isFocused ? 3 : 1.5)
            .shadow(color: isFocused ? Color.accentColor.opacity(0.45) : .clear, radius: 5)
    }

    private var ringColor: Color {
        if isFocused { return .accentColor }
        if isHovered { return .accentColor.opacity(0.4) }
        return .clear
    }
}
