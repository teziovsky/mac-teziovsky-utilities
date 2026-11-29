@testable import TeziovskyUtilities
import XCTest

final class FileReplacementTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FileReplacement-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root {
            try? FileManager.default.removeItem(at: root)
        }
    }

    func testReplacesTheTargetAndKeepsTheSource() async throws {
        let target = root.appendingPathComponent("clip.mp4")
        let source = root.appendingPathComponent("backup.mp4")
        try Data("edited".utf8).write(to: target)
        try Data("original".utf8).write(to: source)

        try await FileReplacement.replace(target, withCopyOf: source)

        XCTAssertEqual(try Data(contentsOf: target), Data("original".utf8))
        XCTAssertEqual(try Data(contentsOf: source), Data("original".utf8))
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path).sorted()
        XCTAssertEqual(names, ["backup.mp4", "clip.mp4"])
    }

    func testMissingSourceLeavesTheTargetInPlace() async throws {
        let target = root.appendingPathComponent("clip.mp4")
        try Data("edited".utf8).write(to: target)

        do {
            try await FileReplacement.replace(target, withCopyOf: root.appendingPathComponent("gone.mp4"))
            XCTFail("Replacing from a missing file must throw.")
        } catch {}

        XCTAssertEqual(try Data(contentsOf: target), Data("edited".utf8))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["clip.mp4"])
    }
}
