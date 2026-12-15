import SwiftUI

/// The outlined icons of the screens' content, drawn as one set in a 24-point box.
/// Toolbar buttons use SF Symbols.
enum Glyph {
    case house
    case photo
    case folder
    case drive
    case drone
    case film
    case document
    case calendar
    case warning
    case trash
    case arrowUp
    case checkmark
    case lock
}

/// A glyph in the current foreground color. `lineWidth` is measured in the 24-point box.
struct GlyphIcon: View {
    let glyph: Glyph
    var size: CGFloat = 18
    var lineWidth: CGFloat = 1.9

    var body: some View {
        GlyphShape(glyph: glyph)
            .stroke(style: StrokeStyle(lineWidth: size / 24 * lineWidth, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

private struct GlyphShape: Shape {
    private static let drawings: [Glyph: @Sendable (inout Path) -> Void] = [
        .house: house, .photo: photo, .folder: folder, .drive: drive, .drone: drone, .film: film,
        .document: document, .calendar: calendar, .warning: warning, .trash: trash, .arrowUp: arrowUp,
        .checkmark: checkmark, .lock: lock
    ]

    let glyph: Glyph

    func path(in rect: CGRect) -> Path {
        var path = Path()
        Self.drawings[glyph]?(&path)
        return path.applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width / 24, y: rect.height / 24)
        )
    }

    private static func checkmark(_ path: inout Path) {
        path.line((5, 12.5), (9.5, 17), (19, 7.5))
    }

    private static func house(_ path: inout Path) {
        path.addLines([
            CGPoint(x: 4, y: 11), CGPoint(x: 12, y: 4), CGPoint(x: 20, y: 11), CGPoint(x: 20, y: 20),
            CGPoint(x: 14.5, y: 20), CGPoint(x: 14.5, y: 14), CGPoint(x: 9.5, y: 14), CGPoint(x: 9.5, y: 20),
            CGPoint(x: 4, y: 20)
        ])
        path.closeSubpath()
    }

    private static func photo(_ path: inout Path) {
        path.addRoundedRect(in: CGRect(x: 3, y: 5, width: 18, height: 14), cornerSize: CGSize(width: 3, height: 3))
        path.addEllipse(in: CGRect(x: 6.9, y: 8.4, width: 3.2, height: 3.2))
        path.addLines([
            CGPoint(x: 3.5, y: 17), CGPoint(x: 8.5, y: 13), CGPoint(x: 12, y: 15.5), CGPoint(x: 16, y: 11),
            CGPoint(x: 20.5, y: 15)
        ])
    }

    private static func folder(_ path: inout Path) {
        path.move(to: CGPoint(x: 3, y: 12))
        path.addArc(tangent1End: CGPoint(x: 3, y: 5.5), tangent2End: CGPoint(x: 9, y: 5.5), radius: 2)
        path.addLine(to: CGPoint(x: 9, y: 5.5))
        path.addLine(to: CGPoint(x: 11, y: 8))
        path.addArc(tangent1End: CGPoint(x: 21, y: 8), tangent2End: CGPoint(x: 21, y: 19), radius: 2)
        path.addArc(tangent1End: CGPoint(x: 21, y: 19), tangent2End: CGPoint(x: 3, y: 19), radius: 2)
        path.addArc(tangent1End: CGPoint(x: 3, y: 19), tangent2End: CGPoint(x: 3, y: 12), radius: 2)
        path.closeSubpath()
    }

    private static func drive(_ path: inout Path) {
        path.move(to: CGPoint(x: 6, y: 5))
        path.addLine(to: CGPoint(x: 18, y: 5))
        path.addLine(to: CGPoint(x: 21, y: 14))
        path.addArc(tangent1End: CGPoint(x: 21, y: 19), tangent2End: CGPoint(x: 3, y: 19), radius: 1.5)
        path.addArc(tangent1End: CGPoint(x: 3, y: 19), tangent2End: CGPoint(x: 3, y: 14), radius: 1.5)
        path.addLine(to: CGPoint(x: 3, y: 14))
        path.closeSubpath()
        path.addLines([CGPoint(x: 3, y: 14), CGPoint(x: 21, y: 14)])
        path.addLines([CGPoint(x: 17, y: 16.5), CGPoint(x: 17.5, y: 16.5)])
    }

    private static func drone(_ path: inout Path) {
        let rotors = [
            CGPoint(x: 5.5, y: 6.5), CGPoint(x: 18.5, y: 6.5), CGPoint(x: 5.5, y: 17.5), CGPoint(x: 18.5, y: 17.5)
        ]
        for rotor in rotors {
            path.addEllipse(in: CGRect(x: rotor.x - 2.8, y: rotor.y - 2.8, width: 5.6, height: 5.6))
            // The arm from the rotor to the body.
            let right: CGFloat = rotor.x < 12 ? 1 : -1
            let down: CGFloat = rotor.y < 12 ? 1 : -1
            path.addLines([
                CGPoint(x: rotor.x + 2 * right, y: rotor.y + 2 * down),
                CGPoint(x: rotor.x + 4 * right, y: rotor.y + 4 * down)
            ])
        }
        path.addRoundedRect(
            in: CGRect(x: 9.5, y: 9.5, width: 5, height: 5), cornerSize: CGSize(width: 1.5, height: 1.5)
        )
    }

    private static func film(_ path: inout Path) {
        path.box(3.5, 5, 17, 14, radius: 2.5)
        path.line((8, 5), (8, 19))
        path.line((16, 5), (16, 19))
        path.line((3.5, 12), (20.5, 12))
    }

    private static func document(_ path: inout Path) {
        path.line((7, 3.5), (14, 3.5), (18, 7.5), (18, 20.5), (7, 20.5))
        path.closeSubpath()
        path.line((14, 3.5), (14, 7.5), (18, 7.5))
    }

    private static func calendar(_ path: inout Path) {
        path.box(4, 5.5, 16, 14, radius: 2.5)
        path.line((4, 10), (20, 10))
        path.line((8.5, 3.5), (8.5, 7.5))
        path.line((15.5, 3.5), (15.5, 7.5))
    }

    private static func warning(_ path: inout Path) {
        path.line((12, 4.5), (20.5, 19.5), (3.5, 19.5))
        path.closeSubpath()
        path.line((12, 10.5), (12, 14.5))
        path.line((12, 16.9), (12, 17))
    }

    private static func trash(_ path: inout Path) {
        path.line((5, 7), (19, 7))
        path.line((10, 7), (10, 4.5), (14, 4.5), (14, 7))
        path.line((7, 7), (8, 19.5), (16, 19.5), (17, 7))
    }

    private static func arrowUp(_ path: inout Path) {
        path.line((12, 19), (12, 5.5))
        path.line((6, 11), (12, 5), (18, 11))
    }

    private static func lock(_ path: inout Path) {
        path.box(5.5, 11, 13, 9, radius: 2.5)
        path.move(to: CGPoint(x: 8.5, y: 11))
        path.addLine(to: CGPoint(x: 8.5, y: 8))
        path.addArc(
            center: CGPoint(x: 12, y: 8), radius: 3.5, startAngle: .degrees(180), endAngle: .degrees(0),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: 15.5, y: 11))
    }
}

private extension Path {
    mutating func line(_ points: (CGFloat, CGFloat)...) {
        addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
    }

    mutating func box(_ left: CGFloat, _ top: CGFloat, _ width: CGFloat, _ height: CGFloat, radius: CGFloat) {
        addRoundedRect(
            in: CGRect(x: left, y: top, width: width, height: height),
            cornerSize: CGSize(width: radius, height: radius)
        )
    }
}
