import SwiftUI

/// The small capsule button inside groups and beside their titles.
struct SmallButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12))
            .foregroundStyle(Palette.text)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(Palette.control, in: Capsule())
            .overlay { Capsule().strokeBorder(Palette.controlBorder) }
            .brightness(configuration.isPressed ? -0.08 : 0)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Capsule())
    }
}

extension View {
    /// The main button of a screen or sheet.
    func prominentGlass(isDestructive: Bool = false) -> some View {
        fontWeight(.semibold)
            .buttonStyle(.glassProminent)
            .tint(isDestructive ? Palette.danger : Palette.fill)
    }

    /// A neutral glass button; the window's tint would color it like the main one.
    func plainGlass() -> some View {
        buttonStyle(.glass).tint(nil as Color?)
    }
}

extension ButtonStyle where Self == SmallButtonStyle {
    static var small: SmallButtonStyle { SmallButtonStyle() }
}

/// A status with its symbol, e.g. a green check and "Allowed".
struct StatusLabel: View {
    private let text: String
    private let glyph: Glyph?
    private let color: Color

    init(_ text: String, glyph: Glyph?, color: Color) {
        self.text = text
        self.glyph = glyph
        self.color = color
    }

    init(_ status: HomeStatus) {
        switch status.level {
        case .good: self.init(status.text, glyph: .checkmark, color: Palette.green)
        case .warning: self.init(status.text, glyph: .warning, color: Palette.orange)
        case .neutral: self.init(status.text, glyph: nil, color: Palette.secondary)
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            if let glyph {
                GlyphIcon(glyph: glyph, size: 15, lineWidth: 2.3)
            }
            Text(text)
                .lineLimit(1)
        }
        .foregroundStyle(color)
    }
}

/// A choice shown as its current value and the round up-down arrows, as in System Settings.
struct ValueMenu<Value: Hashable>: View {
    let label: String
    @Binding var selection: Value
    let options: [Value]
    /// What the row shows when the menu's own titles are longer.
    var valueTitle: ((Value) -> String)?
    let title: (Value) -> String

    private var value: String { (valueTitle ?? title)(selection) }

    var body: some View {
        Menu {
            Picker(label, selection: $selection) {
                ForEach(options, id: \.self) { Text(title($0)).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Text(value)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .frame(width: 20, height: 20)
                    .background(Palette.control, in: Circle())
            }
            .padding(.leading, 8)
            .padding(.trailing, 4)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}

/// The thin progress bar of the running screens.
struct BarProgressStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        GeometryReader { proxy in
            Capsule()
                .fill(Palette.track)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Palette.fill)
                        .frame(width: proxy.size.width * min(max(configuration.fractionCompleted ?? 0, 0), 1))
                }
                .clipShape(Capsule())
        }
        .frame(height: 6)
    }
}

extension ProgressViewStyle where Self == BarProgressStyle {
    static var bar: BarProgressStyle { BarProgressStyle() }
}

/// A checkbox that can also be half-selected, for a folder whose files are partly included.
struct FolderCheckbox: View {
    let label: String
    let selection: LocalMediaFolderSelection
    let toggle: () -> Void

    var body: some View {
        // Two sources that disagree are how SwiftUI draws the mixed state.
        Toggle(label, sources: [selection != .none, selection == .all].map(Source.init), isOn: \.isOn)
            .toggleStyle(.checkbox)
            .labelsHidden()
            .allowsHitTesting(false)
            .overlay {
                Button(action: toggle) { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label)
            }
            .accessibilityElement(children: .combine)
    }

    private struct Source {
        let value: Bool
        var isOn: Binding<Bool> { .constant(value) }
    }
}
