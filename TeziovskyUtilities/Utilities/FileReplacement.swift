import Foundation

/// Replaces a file without ever leaving neither copy in place.
enum FileReplacement {
    /// Copies `source` next to `target` and swaps it in. The source may be on another volume
    /// (e.g. a backup on the boot disk for a file on an external drive), so the copy, which can
    /// be gigabytes, runs off the caller's actor. `target` is only replaced once the copy is
    /// complete, and `source` is left untouched.
    nonisolated static func replace(_ target: URL, withCopyOf source: URL) async throws {
        let fileManager = FileManager.default
        let staged = target.deletingLastPathComponent()
            .appendingPathComponent(".replacement-\(UUID().uuidString)-\(target.lastPathComponent)")
        do {
            // Inside the `do`: a copy that fails partway still leaves a staged file to remove.
            try fileManager.copyItem(at: source, to: staged)
            if fileManager.fileExists(atPath: target.path) {
                _ = try fileManager.replaceItemAt(target, withItemAt: staged, options: .usingNewMetadataOnly)
            } else {
                try fileManager.moveItem(at: staged, to: target)
            }
        } catch {
            try? fileManager.removeItem(at: staged)
            throw error
        }
    }
}
