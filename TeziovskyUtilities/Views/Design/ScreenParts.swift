import SwiftUI

/// A step's name and what it found, at the top of the screen.
struct StepHeader: View {
    let title: String
    let subtitle: String

    init(_ title: String, _ subtitle: String) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 26, weight: .bold))
                .tracking(-0.2)
                .frame(minHeight: 32)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.system(size: 13))
                .lineSpacing(2)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 1)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The centered tile, name and description that open Home, the start screens and the Settings panes.
struct PageHeader: View {
    let route: AppRoute
    let title: String
    let subtitle: String

    init(_ route: AppRoute, _ title: String, _ subtitle: String) {
        self.route = route
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(spacing: 7) {
            RouteTile(route: route, size: 56)
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .frame(minHeight: 27)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.system(size: 13))
                .lineSpacing(2)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 1)
                .frame(maxWidth: 440, minHeight: 18)
        }
        .multilineTextAlignment(.center)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity)
    }
}

/// The scrolling column of groups every screen is made of. A new `step` starts again from the top.
struct ScreenColumn<Content: View>: View {
    private static var maxWidth: CGFloat { 860 }

    let step: AnyHashable
    @ViewBuilder let content: Content

    init(step: some Hashable = 0, @ViewBuilder content: () -> Content) {
        self.step = AnyHashable(step)
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                content
            }
            .frame(maxWidth: Self.maxWidth)
            .padding(.top, 6)
            .padding(.leading, 20)
            .padding(.trailing, 24)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .id(step)
    }
}

/// A screen with nothing to list yet: a large icon, what to do, and the buttons that do it.
struct EmptyScreen<Actions: View>: View {
    private let glyph: Glyph
    private let color: Color
    private let title: String
    private let message: String
    private let actions: Actions

    init(
        _ glyph: Glyph, color: Color = Palette.accent, title: String, message: String,
        @ViewBuilder actions: () -> Actions = { EmptyView() }
    ) {
        self.glyph = glyph
        self.color = color
        self.title = title
        self.message = message
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: 10) {
            GlyphIcon(glyph: glyph, size: 46, lineWidth: 1.4)
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .frame(minHeight: 26)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.system(size: 13))
                .lineSpacing(2)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 1)
                // Without a minimum, the text's height at zero width becomes the window's minimum height.
                .frame(maxWidth: 380, minHeight: 18)
            HStack(spacing: 8) { actions }
                .controlSize(.extraLarge)
                .font(.system(size: 13))
                .padding(.top, 8)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 40)
        .padding(.bottom, 52)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The title, content and bottom-right buttons of a sheet.
struct SheetFrame<Content: View, Buttons: View>: View {
    private static var cornerRadius: CGFloat { 26 }

    let title: String
    var width: CGFloat = 460
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 23)
                .accessibilityAddTraits(.isHeader)
            content
                .font(.system(size: 13))
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                buttons
            }
            .controlSize(.extraLarge)
            .font(.system(size: 13))
        }
        .foregroundStyle(Palette.text)
        .padding(25)
        .frame(width: width)
        .background {
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .fill(Palette.sheet)
                .strokeBorder(Palette.sidebarBorder)
        }
        .presentationBackground(.clear)
        .background(WindowAccessor { window in
            // The sheet's window has smaller corners, which would show behind these.
            guard let frame = window?.contentView?.superview else { return }
            frame.wantsLayer = true
            frame.layer?.cornerRadius = Self.cornerRadius
            frame.layer?.cornerCurve = .continuous
            frame.layer?.masksToBounds = true
        })
    }
}

extension View {
    /// Lets Esc do what this sheet's default button does; a button can only have one key.
    func escapeKey(_ action: @escaping () -> Void) -> some View {
        background {
            Button("Close", action: action)
                .keyboardShortcut(.cancelAction)
                .hidden()
                .accessibilityHidden(true)
        }
    }
}

/// A question asked before files change.
struct Confirmation: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let action: String
    var isDestructive = false
    let perform: () -> Void
}

extension View {
    /// Presents the question as a sheet. Return and Esc both cancel, so nothing happens by accident.
    func confirmation(_ item: Binding<Confirmation?>) -> some View {
        sheet(item: item) { confirmation in
            ConfirmationSheet(confirmation: confirmation) { item.wrappedValue = nil }
        }
    }
}

private struct ConfirmationSheet: View {
    let confirmation: Confirmation
    let dismiss: () -> Void

    var body: some View {
        SheetFrame(title: confirmation.title, width: 400) {
            Text(confirmation.message)
                .lineSpacing(2)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 1)
        } buttons: {
            Button("Cancel", role: .cancel, action: dismiss)
                .plainGlass()
                .keyboardShortcut(.defaultAction)
                .escapeKey(dismiss)
            Button(confirmation.action) {
                dismiss()
                confirmation.perform()
            }
            .prominentGlass(isDestructive: confirmation.isDestructive)
        }
    }
}

// MARK: - Toolbar

/// Dims what scrolls under the toolbar, so its title and buttons stay readable.
struct ToolbarScrim: View {
    var height: CGFloat = 68

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Palette.window.opacity(0.84), location: 0),
                .init(color: Palette.window.opacity(0.84), location: 0.7),
                .init(color: Palette.window.opacity(0), location: 1)
            ],
            startPoint: .top, endPoint: .bottom
        )
        .frame(height: height)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Back, at the start of every workflow's toolbar.
struct BackToolbarItem: ToolbarContent {
    @Environment(AppState.self) private var appState
    var help = "Back (⌘[ or Esc)"
    var action: (() -> Void)?

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                if let action { action() } else { appState.run(.back) }
            } label: {
                Label("Back", systemImage: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
            }
            .help(help)
        }
    }
}

/// The step's main button, last in the toolbar; Return presses it.
struct PrimaryToolbarItem: ToolbarContent {
    let title: String
    let help: String
    var isDestructive = false
    var isDisabled = false
    let action: () -> Void

    init(
        _ title: String, help: String, isDestructive: Bool = false, isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.help = help
        self.isDestructive = isDestructive
        self.isDisabled = isDisabled
        self.action = action
    }

    var body: some ToolbarContent {
        ToolbarSpacer(.fixed)
        ToolbarItem(placement: .primaryAction) {
            Button(title, action: action)
                .prominentGlass(isDestructive: isDestructive)
                .keyboardShortcut(.defaultAction)
                .disabled(isDisabled)
                .help("\(help) (↩)")
        }
    }
}

/// A secondary toolbar button with its own glass capsule.
struct SecondaryToolbarItem: ToolbarContent {
    let title: String
    var symbol: String?
    let help: String
    var isDisabled = false
    let action: () -> Void

    init(
        _ title: String, symbol: String? = nil, help: String, isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.symbol = symbol
        self.help = help
        self.isDisabled = isDisabled
        self.action = action
    }

    var body: some ToolbarContent {
        ToolbarSpacer(.fixed)
        ToolbarItem(placement: .primaryAction) {
            Button(action: action) {
                if let symbol {
                    Label(title, systemImage: symbol)
                        .font(.system(size: 13, weight: .medium))
                } else {
                    Text(title)
                        .fontWeight(.regular)
                        .padding(.horizontal, 11)
                }
            }
            .disabled(isDisabled)
            .help(help)
        }
    }
}

/// A magnifier that opens into a field filtering the files below.
struct FilterToolbarItem: ToolbarContent {
    @Binding var text: String

    var body: some ToolbarContent {
        ToolbarSpacer(.fixed)
        ToolbarItem(placement: .primaryAction) {
            FilterField(text: $text)
        }
    }
}

private struct FilterField: View {
    @Binding var text: String
    @State private var isOpen = false
    @FocusState private var isFocused: Bool

    var body: some View {
        if isOpen || !text.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Palette.secondary)
                TextField("Filter files", text: $text)
                    .textFieldStyle(.plain)
                    .focused($isFocused)
                if !text.isEmpty {
                    Button {
                        text = ""
                        isOpen = false
                    } label: {
                        Label("Clear", systemImage: "xmark.circle.fill")
                            .labelStyle(.iconOnly)
                            .foregroundStyle(Palette.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Show every file again")
                }
            }
            .padding(.horizontal, 10)
            .frame(width: 190)
            .onAppear { isFocused = true }
            .onChange(of: isFocused) { _, focused in
                if !focused, text.isEmpty { isOpen = false }
            }
        } else {
            Button {
                isOpen = true
            } label: {
                Label("Filter files", systemImage: "magnifyingglass")
                    .font(.system(size: 13, weight: .medium))
            }
            .help("Filter files")
        }
    }
}
