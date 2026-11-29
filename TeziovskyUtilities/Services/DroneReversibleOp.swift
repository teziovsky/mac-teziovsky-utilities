import Foundation

/// A single reversible filesystem change recorded so a finalize step can be undone.
enum DroneReversibleOp {
    case restoreFile(target: URL, backup: URL)
    case restoreDates(url: URL, creation: Date?, modification: Date?)
    case move(from: URL, to: URL)
    case untrash(original: URL, trashed: URL)

    /// Puts things back the way they were before the change.
    func reverse() async throws {
        let fileManager = FileManager.default
        switch self {
        case let .restoreFile(target, backup):
            // The backup stays until the step's backups are cleaned up.
            try await FileReplacement.replace(target, withCopyOf: backup)
        case let .restoreDates(url, creation, modification):
            var attributes: [FileAttributeKey: Any] = [:]
            if let creation { attributes[.creationDate] = creation }
            if let modification { attributes[.modificationDate] = modification }
            if !attributes.isEmpty {
                try fileManager.setAttributes(attributes, ofItemAtPath: url.path)
            }
        case let .move(from, to):
            try Self.ensureParentExists(of: from, fileManager: fileManager)
            try fileManager.moveItem(at: to, to: from)
        case let .untrash(original, trashed):
            try Self.ensureParentExists(of: original, fileManager: fileManager)
            try fileManager.moveItem(at: trashed, to: original)
        }
    }

    static func ensureParentExists(of url: URL, fileManager: FileManager) throws {
        let parent = url.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: parent.path) {
            try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
        }
    }
}
