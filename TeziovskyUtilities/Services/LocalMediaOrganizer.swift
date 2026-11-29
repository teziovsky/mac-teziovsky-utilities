import Foundation

enum LocalMediaOrganizer {
    static func move(_ item: LocalMediaOrganizationItem, fileManager: FileManager = .default) async throws {
        try Task.checkCancellation()
        guard fileManager.fileExists(atPath: item.sourceURL.path) else {
            throw CocoaError(
                .fileNoSuchFile,
                userInfo: [NSLocalizedDescriptionKey: "The source file no longer exists. Rescan before organizing."]
            )
        }
        guard !fileManager.fileExists(atPath: item.destinationURL.path) else {
            throw CocoaError(
                .fileWriteFileExists,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "The previewed destination now exists. Rescan to generate a new collision-safe name."
                ]
            )
        }

        let evidence = try await MediaMetadataReader.readDateEvidence(
            url: item.sourceURL,
            isVideo: item.isVideo
        )
        // Re-plan on the fresh dates: the move still applies if it lands in the same folder for
        // the same deciding date (an embedded date can decide, not only the oldest one). A Live
        // Photo motion file follows its still's folder, so only its deciding date is compared.
        let replanned = LocalMediaOrganizationPlanner.plan(
            fileURL: item.sourceURL,
            relativePath: item.sourceRelativePath,
            rootDirectory: item.rootDirectory,
            evidence: evidence,
            isVideo: item.isVideo,
            groupsWithPhotos: item.groupsWithPhotos
        )
        guard case .move(let fresh) = replanned,
              item.groupsWithPhotos
              || fresh.destinationURL.deletingLastPathComponent().standardizedFileURL.path
              == item.destinationURL.deletingLastPathComponent().standardizedFileURL.path,
              abs(fresh.proposedDate.timeIntervalSince(item.proposedDate)) <=
              FileDateRepairPlanner.timestampTolerance else {
            throw CocoaError(
                .fileReadUnknown,
                userInfo: [NSLocalizedDescriptionKey: "Dates changed since the preview. Rescan before organizing."]
            )
        }

        try Task.checkCancellation()
        try fileManager.createDirectory(
            at: item.destinationURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try fileManager.moveItem(at: item.sourceURL, to: item.destinationURL)
    }
}

/// Where the Local Photos workflow is: lives in the service so shortcuts can move it.
enum LocalPhotosWorkflowStep: Int, CaseIterable {
    case convert
    case repair
    case organize
    case complete

    var previous: LocalPhotosWorkflowStep? {
        LocalPhotosWorkflowStep(rawValue: rawValue - 1)
    }

    var title: String {
        switch self {
        case .convert: return "Convert Media"
        case .repair: return "Repair Dates"
        case .organize: return "Organize Files"
        case .complete: return "Summary"
        }
    }
}

/// The three reviewable steps of the Local Photos workflow; exclusions are kept per step.
enum LocalMediaStep: Hashable, Sendable {
    case conversion
    case repair
    case organization
    case replacement
}

/// Path search for the review lists: case-insensitive and folding letters like "Ł" or "ż"
/// to ASCII, which `.diacriticInsensitive` alone does not do.
enum LocalMediaListFilter {
    static func matches(_ path: String, query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        return fold(path).contains(fold(trimmed))
    }

    private static func fold(_ text: String) -> String {
        (text.applyingTransform(StringTransform("Latin-ASCII"), reverse: false) ?? text).lowercased()
    }
}
