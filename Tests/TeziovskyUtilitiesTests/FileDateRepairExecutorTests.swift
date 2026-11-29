import CoreGraphics
import ImageIO
@testable import TeziovskyUtilities
import XCTest

final class FileDateRepairExecutorTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FileDateRepairExecutor-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root {
            try? FileManager.default.removeItem(at: root)
        }
    }

    func testRepairSetsFinderDatesToTheCaptureTimeAndLeavesNoBackup() async throws {
        let url = try makePhoto()
        let item = try await makeItem(for: url)

        try await FileDateRepairExecutor.repair(item)

        // 14:30 at UTC+2 is 12:30 UTC.
        let captured = Date(timeIntervalSince1970: 1_434_371_400)
        let values = try url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        XCTAssertEqual(try XCTUnwrap(values.creationDate).timeIntervalSince(captured), 0, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(values.contentModificationDate).timeIntervalSince(captured), 0, accuracy: 1)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["photo.jpg"])
    }

    func testFailedChangeRestoresTheOriginalAndRemovesTheBackup() async throws {
        let url = try makePhoto()
        let original = try Data(contentsOf: url)
        let created = Date(timeIntervalSince1970: 1_000_000_000)
        struct ChangeFailed: Error {}

        do {
            try await FileDateRepairExecutor.withBackup(of: url, created: created, modified: created) {
                try Data("half-written".utf8).write(to: url)
                throw ChangeFailed()
            }
            XCTFail("A failed change must throw.")
        } catch is ChangeFailed {}

        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["photo.jpg"])
        XCTAssertEqual(try Data(contentsOf: url), original)
        let values = try url.resourceValues(forKeys: [.creationDateKey])
        XCTAssertEqual(try XCTUnwrap(values.creationDate).timeIntervalSince(created), 0, accuracy: 1)
    }

    func testFailedRollbackKeepsTheBackupAndNamesItInTheError() async throws {
        let url = try makePhoto()
        let original = try Data(contentsOf: url)
        struct Failed: Error {}

        var message = ""
        do {
            try await FileDateRepairExecutor.withBackup(
                of: url,
                created: Date(),
                modified: Date(),
                restoreBackup: { _, _, _, _ in throw Failed() },
                {
                    try Data("half-written".utf8).write(to: url)
                    throw Failed()
                }
            )
            XCTFail("A change whose rollback fails must throw.")
        } catch {
            message = error.localizedDescription
        }

        let backups = try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { $0.hasPrefix(".date-repair-backup-") }
        XCTAssertEqual(backups.count, 1, "The backup is the only untouched copy and must survive.")
        let backupName = try XCTUnwrap(backups.first)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent(backupName)), original)
        XCTAssertTrue(message.contains(backupName), "The error must say where the original is: \(message)")
    }

    private func makeItem(for url: URL) async throws -> FileDateRepairItem {
        let evidence = try await MediaMetadataReader.readDateEvidence(url: url, isVideo: false)
        return try XCTUnwrap(FileDateRepairPlanner.makeItem(
            fileURL: url,
            relativePath: url.lastPathComponent,
            evidence: evidence
        ))
    }

    private func makePhoto() throws -> URL {
        let url = root.appendingPathComponent("photo.jpg")
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let destination = try XCTUnwrap(
            CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil)
        )
        let properties: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2015:06:15 14:30:00",
                kCGImagePropertyExifOffsetTimeOriginal: "+02:00"
            ]
        ]
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return url
    }
}
