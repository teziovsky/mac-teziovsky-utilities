import Foundation
@testable import TeziovskyUtilities
import XCTest

final class AppDateTextTests: XCTestCase {
    func testUsesOneEnglishFormatWhateverTheMacsRegion() throws {
        let date = try XCTUnwrap(Self.date(2019, 7, 14, 18, 5))
        XCTAssertEqual(AppDateText.dateTime(date), "14 Jul 2019, 18:05")
        XCTAssertEqual(AppDateText.day(date), "14 Jul 2019")
    }

    func testShowsSecondsOnlyWhenTheMinutesWouldLookTheSame() throws {
        let date = try XCTUnwrap(Self.date(2019, 7, 14, 18, 5))
        XCTAssertEqual(AppDateText.change(from: date.addingTimeInterval(120), to: date).old, "14 Jul 2019, 18:07")
        let close = AppDateText.change(from: date.addingTimeInterval(9), to: date)
        XCTAssertEqual(close.old, "14 Jul 2019, 18:05:09")
        XCTAssertEqual(close.new, "14 Jul 2019, 18:05:00")
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date? {
        Calendar(identifier: .gregorian).date(
            from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        )
    }
}

final class LocalMediaTextTests: XCTestCase {
    func testConvertSubtitle() {
        XCTAssertEqual(
            LocalMediaText.convertSubtitle(count: 42, summary: nil),
            "42 HEIC images or legacy videos need conversion. Nothing is converted until you confirm."
        )
        XCTAssertEqual(
            LocalMediaText.convertSubtitle(count: 1, summary: nil),
            "1 HEIC image or legacy video needs conversion. Nothing is converted until you confirm."
        )
        XCTAssertEqual(LocalMediaText.convertSubtitle(count: 0, summary: nil), "No media needs conversion.")
        XCTAssertEqual(
            LocalMediaText.convertSubtitle(
                count: 0, summary: LocalMediaConversionSummary(converted: 40, failed: 2, total: 42)
            ),
            "40 converted, 2 failed."
        )
    }

    func testConversionRowSaysWhatHappensToTheOriginal() {
        XCTAssertEqual(
            LocalMediaText.conversionDetail(destination: "2019/IMG_2041.jpg", keepsOriginal: false, renamed: false),
            "Becomes IMG_2041.jpg. Original goes to the Trash after verification"
        )
        XCTAssertEqual(
            LocalMediaText.conversionDetail(destination: "IMG_2041-1.jpg", keepsOriginal: true, renamed: true),
            "Becomes IMG_2041-1.jpg, renamed because the name is taken. Original is kept"
        )
    }

    func testRepairSubtitle() {
        XCTAssertEqual(
            LocalMediaText.repairSubtitle(scanned: 284, wrong: 214, repaired: 0, remaining: 214),
            "284 files scanned, 214 have a wrong date. Nothing changes until you confirm."
        )
        XCTAssertEqual(
            LocalMediaText.repairSubtitle(scanned: 284, wrong: 1, repaired: 0, remaining: 1),
            "284 files scanned, 1 has a wrong date. Nothing changes until you confirm."
        )
        XCTAssertEqual(
            LocalMediaText.repairSubtitle(scanned: 284, wrong: 0, repaired: 0, remaining: 0),
            "284 files scanned. No incorrect dates found."
        )
        XCTAssertEqual(
            LocalMediaText.repairSubtitle(scanned: 284, wrong: 214, repaired: 100, remaining: 114),
            "284 files scanned, 100 of 214 dates repaired, 114 remaining."
        )
        XCTAssertEqual(
            LocalMediaText.repairSubtitle(scanned: 284, wrong: 214, repaired: 212, remaining: 0),
            "284 files scanned, 212 of 214 dates repaired."
        )
    }

    func testOrganizeSubtitle() {
        XCTAssertEqual(
            LocalMediaText.organizeSubtitle(moves: 318, scanned: 884, alreadyOrganized: 551),
            "318 moves planned from 884 files, 551 already organized. Videos go under YYYY/_Filmy."
        )
        XCTAssertEqual(
            LocalMediaText.organizeSubtitle(moves: 0, scanned: 884, alreadyOrganized: 884),
            "All 884 scanned files are already organized."
        )
    }

    func testOrganizeRow() throws {
        let date = try XCTUnwrap(AppDateTextTests.date(2023, 5, 8))
        XCTAssertEqual(
            LocalMediaText.organizationDetail(
                destination: "2023/IMG_7731.jpg", date: date, source: .exifOriginal, renamed: false
            ),
            "Moves to 2023/IMG_7731.jpg, 8 May 2023 from EXIF Date Taken"
        )
        XCTAssertEqual(
            LocalMediaText.organizationDetail(
                destination: "2023/IMG_7740-1.jpg", date: date, source: .exifOriginal, renamed: true
            ),
            "Moves to 2023/IMG_7740-1.jpg, renamed because the name is taken"
        )
    }

    func testRepairButtonNamesTheChunk() {
        XCTAssertEqual(LocalMediaText.chunkTitle(nil), "All files")
        XCTAssertEqual(LocalMediaText.chunkTitle(100), "100 files")
    }

    func testSummaryHeader() {
        let clean = LocalMediaText.summaryHeader(LocalMediaOrganizationSummary(moved: 318, total: 318))
        XCTAssertEqual(clean.title, "318 files organized")
        XCTAssertEqual(clean.subtitle, "Every file is in its year folder.")
        let failed = LocalMediaText.summaryHeader(LocalMediaOrganizationSummary(moved: 1, failed: 2, total: 3))
        XCTAssertEqual(failed.title, "1 file organized")
        XCTAssertEqual(failed.subtitle, "2 files could not be moved. They stayed where they were.")
        let cancelled = LocalMediaText.summaryHeader(
            LocalMediaOrganizationSummary(moved: 5, total: 9, wasCancelled: true)
        )
        XCTAssertEqual(cancelled.subtitle, "Cancelled. Files already moved stay in their year folders.")
        XCTAssertEqual(LocalMediaText.summaryHeader(nil).title, "Nothing to organize")
    }
}

final class DroneTextTests: XCTestCase {
    func testCompressionStatesFollowTheQueue() {
        let exports = ["a.mov", "b.mov", "c.mov"].map {
            DroneUncompressedExport(id: $0, relativePath: $0, fileSizeBytes: 10)
        }
        let progress = HandBrakeCompressionProgress(
            current: 2, completed: 1, total: 3, filename: "b.mov", fileFraction: 0.64, eta: "00h02m10s",
            isComplete: false, wasCancelled: false
        )
        XCTAssertEqual(
            DroneText.compressionStates(exports: exports, progress: progress, failures: []),
            [.done, .running(fraction: 0.64, text: "64%, 2 min left"), .waiting]
        )
        let failure = OrganizeFailure(filename: "a.mov", message: "No space left")
        XCTAssertEqual(
            DroneText.compressionStates(exports: exports, progress: progress, failures: [failure]).first,
            .failed("No space left")
        )
        XCTAssertEqual(
            DroneText.compressionStates(exports: exports, progress: nil, failures: []), [.waiting, .waiting, .waiting]
        )
    }

    func testRemainingTimeFromHandBrake() {
        XCTAssertEqual(DroneText.remaining("00h02m10s"), "2 min left")
        XCTAssertEqual(DroneText.remaining("01h05m00s"), "1 h 5 min left")
        XCTAssertEqual(DroneText.remaining("00h00m40s"), "less than a minute left")
        XCTAssertNil(DroneText.remaining("soon"))
    }

    func testSizeReduction() {
        XCTAssertEqual(DroneText.sizeReduction(original: 1_000, compressed: 150), "85% smaller")
        XCTAssertNil(DroneText.sizeReduction(original: 1_000, compressed: 1_000))
        XCTAssertNil(DroneText.sizeReduction(original: nil, compressed: 10))
    }

    func testLayoutRowsListOptionalFolders() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("Layout-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["raw", "export"] {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent(name), withIntermediateDirectories: true
            )
        }
        let flat = DroneProjectValidator.validate(projectDirectory: root, config: .default)
        XCTAssertEqual(flat.folders, [
            DroneLayoutFolder(path: "raw", state: .found),
            DroneLayoutFolder(path: "export", state: .found),
            DroneLayoutFolder(path: "export/vertical", state: .missingOptional),
            DroneLayoutFolder(path: "export/horizontal", state: .missingOptional)
        ])
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("raw/vertical"), withIntermediateDirectories: true
        )
        let mismatch = DroneProjectValidator.validate(projectDirectory: root, config: .default)
        XCTAssertTrue(mismatch.folders.contains(DroneLayoutFolder(path: "raw/vertical", state: .found)))
        try FileManager.default.removeItem(at: root.appendingPathComponent("export"))
        let invalid = DroneProjectValidator.validate(projectDirectory: root, config: .default)
        XCTAssertEqual(invalid.folders.first { $0.path == "export" }?.state, .missing)
    }

    func testDeliveredFilesSplitNameAndFolder() {
        XCTAssertEqual(DroneText.split("horizontal/Zakopane.mp4").name, "Zakopane.mp4")
        XCTAssertEqual(DroneText.split("horizontal/Zakopane.mp4").folder, "horizontal")
        XCTAssertNil(DroneText.split("Zakopane.mp4").folder)
    }
}

final class HomeStatusTests: XCTestCase {
    func testDriveStatus() {
        XCTAssertEqual(
            HomeStatus.drive(name: "MEDIA", preflight: .ready(freeBytes: 1)),
            .init(level: .good, text: "MEDIA connected")
        )
        XCTAssertEqual(
            HomeStatus.drive(name: "MEDIA", preflight: .notConnected("…")),
            .init(level: .warning, text: "MEDIA not connected")
        )
        XCTAssertEqual(
            HomeStatus.drive(name: "the drive", preflight: .notChosen), .init(level: .neutral, text: "Not chosen")
        )
    }

    func testPhotosStatus() {
        XCTAssertEqual(HomeStatus.photos(.authorized), .init(level: .good, text: "Allowed"))
        XCTAssertEqual(HomeStatus.photos(.notDetermined), .init(level: .neutral, text: "Not asked yet"))
        XCTAssertEqual(HomeStatus.photos(.limited), .init(level: .warning, text: "Limited access"))
        XCTAssertEqual(HomeStatus.photos(.denied), .init(level: .warning, text: "Not allowed"))
    }

    func testToolStatus() {
        XCTAssertEqual(HomeStatus.tool(.notFound(configuredPathIsInvalid: false)),
                       .init(level: .warning, text: "Not found"))
        XCTAssertEqual(HomeStatus.tool(.configured(URL(fileURLWithPath: "/bin/ls"))),
                       .init(level: .good, text: "Found"))
    }
}

/// The album list in Settings switches albums on ("shown"), while the stored set keeps the hidden ones.
@MainActor
final class ShownAlbumsTests: XCTestCase {
    func testShowingAnAlbumRemovesItFromTheHiddenOnes() {
        let original = AppSettings.omittedFromOrganizeAlbumIDs
        defer { AppSettings.omittedFromOrganizeAlbumIDs = original }
        let state = AppState()
        let album = PhotoAlbum(
            id: "shown-test", name: "a", mediaCount: 1, photoCount: 1, videoCount: 0, collectionIdentifier: "a"
        )
        XCTAssertTrue(state.isAlbumShown(album))
        state.setAlbum(album, shown: false)
        XCTAssertFalse(state.isAlbumShown(album))
        XCTAssertTrue(AppSettings.omittedFromOrganizeAlbumIDs.contains("shown-test"))
        state.setAlbum(album, shown: true)
        XCTAssertTrue(state.isAlbumShown(album))
    }
}
