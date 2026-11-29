@testable import TeziovskyUtilities
import XCTest

/// The album's toolbar Back button goes through the Back command, like ⌘[ and Esc.
@MainActor
final class AlbumBackButtonTests: XCTestCase {
    func testLeavesTheAlbumInOneClick() async throws {
        let state = makeState()
        state.selectedAlbum = album
        state.selectedMediaID = "photo-1"

        state.closeAlbumFromToolbar()
        try await Task.sleep(for: .milliseconds(100))

        XCTAssertNil(state.selectedAlbum, "One click on the album's Back button leaves the album")
        XCTAssertEqual(state.route, .photos)
    }

    func testExplainsItselfWhileOrganizing() {
        let state = makeState()
        state.organizeExporter.setRunningForTesting(true)
        state.selectedAlbum = album

        state.closeAlbumFromToolbar()

        XCTAssertEqual(state.selectedAlbum, album)
        XCTAssertTrue(state.notice?.message.contains("in progress") == true, "\(String(describing: state.notice))")
    }

    private let album = PhotoAlbum(
        id: "a", name: "a", mediaCount: 1, photoCount: 1, videoCount: 0, collectionIdentifier: "a"
    )

    private func makeState() -> AppState {
        let state = AppState()
        state.playsAlertSound = false
        state.isPresentingModalUI = { false }
        state.route = .photos
        return state
    }
}
