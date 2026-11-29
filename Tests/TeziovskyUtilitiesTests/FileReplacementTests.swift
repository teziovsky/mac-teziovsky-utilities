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

    func testACopyThatFailsPartwayLeavesNothingBehind() async throws {
        let target = root.appendingPathComponent("bundle", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try Data("edited".utf8).write(to: target.appendingPathComponent("a.txt"))
        // The copy creates the staged folder, then fails on the unreadable file inside it.
        let source = root.appendingPathComponent("backup", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data("a".utf8).write(to: source.appendingPathComponent("a.txt"))
        let unreadable = source.appendingPathComponent("b.txt")
        try Data("b".utf8).write(to: unreadable)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: unreadable.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: unreadable.path) }

        do {
            try await FileReplacement.replace(target, withCopyOf: source)
            XCTFail("A copy that can't read its source must throw.")
        } catch {}

        XCTAssertEqual(try Data(contentsOf: target.appendingPathComponent("a.txt")), Data("edited".utf8))
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path).sorted()
        XCTAssertEqual(names, ["backup", "bundle"], "A partial copy must not be left next to the target")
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
