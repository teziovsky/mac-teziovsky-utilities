import SwiftUI
import XCTest
@testable import TeziovskyUtilities

@MainActor
final class ScreenLayoutTests: XCTestCase {
    /// The window can't get smaller than its content's minimum. When a wrapping text leaked its
    /// height at zero width, the split view grew past the window and pushed the sidebar off screen.
    func testEmptyScreenFitsTheSmallestWindow() {
        let screen = EmptyScreen(
            .folder, title: "Choose a media folder",
            message: "It is scanned with all its subfolders. Every change is previewed before anything moves."
        )
        let minimum = NSHostingController(rootView: screen).sizeThatFits(in: .zero)
        XCTAssertLessThan(minimum.height, 400)
    }
}
