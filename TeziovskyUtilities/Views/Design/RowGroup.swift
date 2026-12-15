import SwiftUI

/// Rows on one rounded surface with hairlines between them, like a section in System Settings.
/// An optional title sits above (with a small button on its right), a footer below.
struct RowGroup<Content: View, Accessory: View>: View {
    private let title: String?
    private let footer: String?
    private let accessory: Accessory
    private let content: Content

    init(
        _ title: String? = nil, footer: String? = nil,
        @ViewBuilder content: () -> Content, @ViewBuilder accessory: () -> Accessory
    ) {
        self.title = title
        self.footer = footer
        self.content = content()
        self.accessory = accessory()
    }

    var body: some View {
        GroupFrame(title: title, footer: footer) {
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row.rowSeparator(isFirst: row.id == rows.first?.id)
                    }
                }
            }
        } accessory: {
            accessory
        }
    }
}

extension RowGroup where Accessory == EmptyView {
    init(_ title: String? = nil, footer: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title, footer: footer, content: content) { EmptyView() }
    }
}

/// `RowGroup` for long lists: rows are created only as they scroll into view.
struct LazyRowGroup<Item: Identifiable, Row: View, Trailer: View, Accessory: View>: View {
    private let title: String?
    private let items: [Item]
    private let row: (Item) -> Row
    private let trailer: Trailer
    private let accessory: Accessory

    /// `trailer` is one more row after the items, such as "Show all".
    init(
        _ title: String? = nil, items: [Item], @ViewBuilder row: @escaping (Item) -> Row,
        @ViewBuilder trailer: () -> Trailer, @ViewBuilder accessory: () -> Accessory
    ) {
        self.title = title
        self.items = items
        self.row = row
        self.trailer = trailer()
        self.accessory = accessory()
    }

    var body: some View {
        GroupFrame(title: title, footer: nil) {
            LazyVStack(spacing: 0) {
                ForEach(items) { item in
                    row(item).rowSeparator(isFirst: item.id == items.first?.id)
                }
                trailer.rowSeparator(isFirst: items.isEmpty)
            }
        } accessory: {
            accessory
        }
    }
}

extension LazyRowGroup where Trailer == EmptyView, Accessory == EmptyView {
    init(_ title: String? = nil, items: [Item], @ViewBuilder row: @escaping (Item) -> Row) {
        self.init(title, items: items, row: row) { EmptyView() } accessory: { EmptyView() }
    }
}

private struct GroupFrame<Content: View, Accessory: View>: View {
    let title: String?
    let footer: String?
    @ViewBuilder let content: Content
    @ViewBuilder let accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let title {
                HStack(spacing: 12) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    accessory
                }
                .frame(minHeight: 18)
                .padding(.horizontal, 4)
            }
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.group)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            if let footer {
                Text(footer)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.secondary)
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 16)
                    .padding(.horizontal, 4)
            }
        }
    }
}

private extension View {
    func rowSeparator(isFirst: Bool) -> some View {
        overlay(alignment: .top) {
            if !isFirst {
                Palette.line.frame(height: 1)
            }
        }
    }
}

/// One row of a group: leading icon or controls, title with an optional second line, trailing value or buttons.
struct GroupRow<Leading: View, Trailing: View>: View {
    private let title: Text
    private let subtitle: Text?
    private let minHeight: CGFloat
    private let indent: CGFloat
    private let truncation: Text.TruncationMode
    private let leading: Leading
    private let trailing: Trailing

    init(
        _ title: Text, subtitle: Text? = nil, minHeight: CGFloat = 44, indent: CGFloat = 0,
        truncation: Text.TruncationMode = .tail,
        @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.minHeight = minHeight
        self.indent = indent
        self.truncation = truncation
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 11) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                title
                    .lineLimit(1)
                    .truncationMode(truncation)
                    .frame(minHeight: 18)
                if let subtitle {
                    subtitle
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: 16)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) { trailing }
                .fixedSize()
        }
        .font(.system(size: 13))
        .foregroundStyle(Palette.text)
        .padding(.leading, 14 + indent)
        .padding(.trailing, 14)
        .padding(.vertical, 6.5)
        .frame(minHeight: minHeight)
        .contentShape(Rectangle())
    }
}

extension GroupRow where Leading == EmptyView {
    init(
        _ title: String, subtitle: String? = nil, minHeight: CGFloat = 44, indent: CGFloat = 0,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            Text(title), subtitle: subtitle.map { Text($0) }, minHeight: minHeight, indent: indent
        ) { EmptyView() } trailing: { trailing() }
    }
}

extension GroupRow where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil, minHeight: CGFloat = 44, leading: Leading) {
        self.init(Text(title), subtitle: subtitle.map { Text($0) }, minHeight: minHeight, truncation: .middle) {
            leading
        } trailing: {
            EmptyView()
        }
    }
}

extension GroupRow where Leading == EmptyView, Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil) {
        self.init(Text(title), subtitle: subtitle.map { Text($0) }) { EmptyView() } trailing: { EmptyView() }
    }
}

extension GroupRow {
    init(
        _ title: String, subtitle: String? = nil, minHeight: CGFloat = 44, indent: CGFloat = 0,
        truncation: Text.TruncationMode = .middle,
        @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            Text(title), subtitle: subtitle.map { Text($0) }, minHeight: minHeight, indent: indent,
            truncation: truncation, leading: leading, trailing: trailing
        )
    }
}

/// A gray value at a row's right edge.
struct RowValue: View {
    private let text: String
    private let color: Color

    init(_ text: String, color: Color = Palette.secondary) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .foregroundStyle(color)
            .monospacedDigit()
            .lineLimit(1)
    }
}

/// An 18-point outlined icon at the start of a row.
struct RowIcon: View {
    private let glyph: Glyph
    private let color: Color

    init(_ glyph: Glyph, color: Color = Palette.accent) {
        self.glyph = glyph
        self.color = color
    }

    var body: some View {
        GlyphIcon(glyph: glyph)
            .foregroundStyle(color)
    }
}

/// The small arrow of a row that opens something, or that shows more below.
struct RowChevron: View {
    /// nil for a row that opens another place.
    var isExpanded: Bool?

    var body: some View {
        Image(systemName: isExpanded == true ? "chevron.down" : "chevron.right")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Palette.secondary)
            .frame(width: 13, height: 13)
            .accessibilityHidden(true)
    }
}

/// A whole row that acts as a button.
struct RowButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Palette.selection.opacity(configuration.isPressed ? 1 : isHovered ? 0.35 : 0))
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
}
