import Foundation

/// Performs one date repair: backup, metadata rewrite, verification and rollback. Kept out of
/// the main-actor service so copying, ImageIO rewrites and attribute writes never block the UI.
enum FileDateRepairExecutor {
    /// Puts the backup back in place of the file and restores its Finder dates.
    typealias BackupRestore = (_ backup: URL, _ file: URL, _ created: Date, _ modified: Date) throws -> Void

    static func repair(_ item: FileDateRepairItem) async throws {
        let isVideo = MediaFileClassifier.isVideo(item.fileURL.lastPathComponent)
        let before = try await MediaMetadataReader.readDateEvidence(url: item.fileURL, isVideo: isVideo)
        guard let freshItem = FileDateRepairPlanner.makeItem(
            fileURL: item.fileURL,
            relativePath: item.relativePath,
            evidence: before
        ), abs(freshItem.currentCreationDate.timeIntervalSince(item.currentCreationDate)) <=
            FileDateRepairPlanner.timestampTolerance,
            abs(freshItem.proposedDate.timeIntervalSince(item.proposedDate)) <=
            FileDateRepairPlanner.timestampTolerance else {
            throw CocoaError(
                .fileReadUnknown,
                userInfo: [NSLocalizedDescriptionKey: "Dates changed since the scan. Rescan before repairing."]
            )
        }
        guard let originalModification = before.first(where: {
            $0.source == .filesystemModification
        })?.date else {
            throw CocoaError(
                .fileReadUnknown,
                userInfo: [NSLocalizedDescriptionKey: "The modification date could not be read safely."]
            )
        }

        let embeddedSources = Set(
            before.lazy.filter(\.source.isEmbeddedCreationDate).map(\.source)
        )
        let embeddedNeedsSync = FileDateRepairPlanner.embeddedCreationDatesNeedSync(
            before,
            target: item.proposedDate
        )
        try Task.checkCancellation()
        try await withBackup(
            of: item.fileURL,
            created: item.currentCreationDate,
            modified: originalModification
        ) {
            try await synchronizeEmbeddedDates(
                for: item,
                isVideo: isVideo,
                isRequired: embeddedNeedsSync
            )
            try Task.checkCancellation()
            try FileDatePreservation.applyFileDates(
                to: item.fileURL,
                created: item.proposedDate,
                modified: item.proposedDate
            )
            let after = try await MediaMetadataReader.readDateEvidence(
                url: item.fileURL,
                isVideo: isVideo
            )
            try Task.checkCancellation()
            if let failure = FileDateRepairVerification.validate(
                after,
                expectedEmbeddedSources: embeddedNeedsSync ? embeddedSources : [],
                target: item.proposedDate
            ) {
                throw CocoaError(
                    .fileWriteUnknown,
                    userInfo: [NSLocalizedDescriptionKey: failure.message]
                )
            }
        }
    }

    /// Runs `change` against `fileURL` with a backup copy beside it. When `change` throws, the
    /// backup is put back with the given Finder dates. The backup is removed only once the file
    /// is either changed successfully or restored; if the rollback fails too, the backup is the
    /// only untouched copy left, so it stays and the error names it.
    static func withBackup(
        of fileURL: URL,
        created: Date,
        modified: Date,
        restoreBackup: BackupRestore = FileDateRepairExecutor.restoreBackup,
        _ change: () async throws -> Void
    ) async throws {
        let backupURL = try makeBackup(of: fileURL)
        do {
            try await change()
        } catch {
            do {
                try restoreBackup(backupURL, fileURL, created, modified)
            } catch let rollbackError {
                throw CocoaError(
                    .fileWriteUnknown,
                    userInfo: [
                        NSLocalizedDescriptionKey:
                            "\(error.localizedDescription) Rollback also failed: "
                            + "\(rollbackError.localizedDescription) The original is kept as "
                            + "\"\(backupURL.lastPathComponent)\" in the same folder."
                    ]
                )
            }
            try? FileManager.default.removeItem(at: backupURL)
            throw error
        }
        try? FileManager.default.removeItem(at: backupURL)
    }

    private static func synchronizeEmbeddedDates(
        for item: FileDateRepairItem,
        isVideo: Bool,
        isRequired: Bool
    ) async throws {
        guard isRequired else { return }
        if isVideo {
            try await VideoMetadataTransfer.synchronizeCreationDates(
                in: item.fileURL,
                to: item.proposedDate
            )
        } else {
            try FileDatePreservation.synchronizeImageCreationDates(
                in: item.fileURL,
                to: item.proposedDate
            )
        }
    }

    private static func makeBackup(of fileURL: URL) throws -> URL {
        let backupURL = fileURL.deletingLastPathComponent()
            .appendingPathComponent(".date-repair-backup-\(UUID().uuidString)")
            .appendingPathExtension(fileURL.pathExtension)
        try FileManager.default.copyItem(at: fileURL, to: backupURL)
        return backupURL
    }

    static func restoreBackup(
        _ backupURL: URL,
        to fileURL: URL,
        created: Date,
        modified: Date
    ) throws {
        // Swaps the files in one step, so a failure never leaves neither copy in place.
        _ = try FileManager.default.replaceItemAt(
            fileURL,
            withItemAt: backupURL,
            options: .usingNewMetadataOnly
        )
        try FileDatePreservation.restoreFileDates(
            created: created,
            modified: modified,
            to: fileURL
        )
    }
}
