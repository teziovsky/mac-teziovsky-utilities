import Foundation

struct FileDateScanOutput: Sendable {
    let relativePath: String
    let conversionCandidate: LocalMediaConversionItem?
    let repairItem: FileDateRepairItem?
    let organizationCandidate: LocalMediaOrganizationItem?
    /// True when the file is already where organizing would put it.
    let isAlreadyOrganized: Bool
    /// False when no plausible date evidence exists (or the file could not be read).
    let hasUsableDate: Bool
    /// The year the file belongs to when that year folder is outside the scanned folder.
    let outsideScannedFolderYear: String?
    /// Set when the file stays in its year folder because only file-system dates disagree.
    var keptItem: LocalMediaKeptItem?
    /// Set when a "keep originals" conversion left this file next to its converted copy.
    var replaceablePair: LocalMediaReplaceablePair?
    /// Non-fatal problems worth showing (unsupported conversion, unreachable year folder).
    let notices: [FileDateRepairFailure]
    let failure: FileDateRepairFailure?
}

struct FileDateScanOutputs: Sendable {
    let outputs: [FileDateScanOutput]
    let enumerationFailures: [FileDateRepairFailure]
    let livePhotoCompanions: [String: String]
}

struct FileDateScanResult: Sendable {
    let conversionItems: [LocalMediaConversionItem]
    let items: [FileDateRepairItem]
    let organizationItems: [LocalMediaOrganizationItem]
    let organizationSkippedCount: Int
    let keptItems: [LocalMediaKeptItem]
    let replaceablePairs: [LocalMediaReplaceablePair]
    let failures: [FileDateRepairFailure]
    let scannedFileCount: Int
}

enum FileDateRepairScanner {
    static let maximumConcurrentReads = 8

    static func scan(
        directory: URL,
        supportedExtensions: Set<String>,
        conversionConfig: LocalMediaConversionConfig = .default,
        progress: @escaping @Sendable (FileDateRepairProgress) async -> Void
    ) async throws -> FileDateScanResult {
        let scanned = try await scanOutputs(
            directory: directory,
            supportedExtensions: supportedExtensions,
            conversionConfig: conversionConfig,
            progress: progress
        )
        var failures = scanned.enumerationFailures
        var conversionCandidates: [LocalMediaConversionItem] = []
        var items: [FileDateRepairItem] = []
        var organizationCandidates: [LocalMediaOrganizationItem] = []
        var organizationSkippedCount = 0
        var keptItems: [LocalMediaKeptItem] = []
        var replaceablePairs: [LocalMediaReplaceablePair] = []

        for output in scanned.outputs {
            if let item = output.conversionCandidate { conversionCandidates.append(item) }
            if let item = output.repairItem { items.append(item) }
            if let item = output.organizationCandidate { organizationCandidates.append(item) }
            if output.isAlreadyOrganized { organizationSkippedCount += 1 }
            if let kept = output.keptItem { keptItems.append(kept) }
            if let pair = output.replaceablePair { replaceablePairs.append(pair) }
            failures.append(contentsOf: output.notices)
            if let failure = output.failure { failures.append(failure) }
        }

        return FileDateScanResult(
            conversionItems: LocalMediaConversionPlanner.resolveCollisions(
                conversionCandidates,
                rootDirectory: directory
            ),
            items: items.sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending },
            organizationItems: LocalMediaOrganizationPlanner.resolveCollisions(
                organizationCandidates,
                rootDirectory: directory,
                livePhotoCompanions: scanned.livePhotoCompanions
            ),
            organizationSkippedCount: organizationSkippedCount,
            keptItems: keptItems.sorted {
                $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending
            },
            replaceablePairs: LocalMediaReplaceablePair.sorted(replaceablePairs),
            failures: failures,
            scannedFileCount: scanned.outputs.count
        )
    }

    /// Reads every supported file once and returns the per-file outputs, in completion order.
    static func scanOutputs(
        directory: URL,
        supportedExtensions: Set<String>,
        conversionConfig: LocalMediaConversionConfig = .default,
        progress: @escaping @Sendable (FileDateRepairProgress) async -> Void
    ) async throws -> FileDateScanOutputs {
        let enumeration = try enumerateFiles(in: directory, supportedExtensions: supportedExtensions)
        let livePhotoCompanions = LocalMediaOrganizationPlanner.livePhotoCompanions(
            in: enumeration.files.map(\.relativePath)
        )
        var outputs: [FileDateScanOutput] = []
        var nextIndex = 0
        var processed = 0

        try await withThrowingTaskGroup(of: FileDateScanOutput.self) { group in
            func addNext() {
                guard nextIndex < enumeration.files.count else { return }
                let file = enumeration.files[nextIndex]
                nextIndex += 1
                group.addTask {
                    var output = try await scanFile(
                        file,
                        directory: directory,
                        conversionConfig: conversionConfig,
                        groupsWithPhotos: livePhotoCompanions[file.relativePath] != nil
                    )
                    output.replaceablePair = LocalMediaReplaceablePair.detect(
                        originalURL: file.url,
                        relativePath: file.relativePath,
                        isVideo: LocalMediaConversionPlanner.isVideoCandidate(file.url)
                    )
                    return output
                }
            }

            for _ in 0..<min(maximumConcurrentReads, enumeration.files.count) {
                addNext()
            }

            while let output = try await group.next() {
                try Task.checkCancellation()
                processed += 1
                outputs.append(output)
                if processed == enumeration.files.count || processed.isMultiple(of: 20) {
                    await progress(
                        FileDateRepairProgress(
                            processed: processed,
                            total: enumeration.files.count,
                            currentPath: output.relativePath
                        )
                    )
                }
                addNext()
            }
        }

        return FileDateScanOutputs(
            outputs: outputs,
            enumerationFailures: enumeration.failures,
            livePhotoCompanions: livePhotoCompanions
        )
    }

    private static func scanFile(
        _ file: (url: URL, relativePath: String),
        directory: URL,
        conversionConfig: LocalMediaConversionConfig,
        groupsWithPhotos: Bool
    ) async throws -> FileDateScanOutput {
        try Task.checkCancellation()
        var notices: [FileDateRepairFailure] = []
        var conversionCandidate: LocalMediaConversionItem?
        switch await LocalMediaConversionPlanner.plan(
            fileURL: file.url,
            relativePath: file.relativePath,
            rootDirectory: directory,
            config: conversionConfig
        ) {
        case .convert(let item):
            conversionCandidate = item
        case .notNeeded:
            break
        case .unsupported(let reason):
            notices.append(FileDateRepairFailure(relativePath: file.relativePath, message: reason))
        }

        do {
            let isVideo = LocalMediaConversionPlanner.isVideoCandidate(file.url)
            let evidence = try await MediaMetadataReader.readDateEvidence(url: file.url, isVideo: isVideo)
            let repairItem = FileDateRepairPlanner.makeItem(
                fileURL: file.url,
                relativePath: file.relativePath,
                evidence: evidence
            )
            var organizationCandidate: LocalMediaOrganizationItem?
            var isAlreadyOrganized = false
            var outsideYear: String?
            var keptItem: LocalMediaKeptItem?
            switch LocalMediaOrganizationPlanner.plan(
                fileURL: file.url,
                relativePath: file.relativePath,
                rootDirectory: directory,
                evidence: evidence,
                isVideo: isVideo,
                groupsWithPhotos: groupsWithPhotos
            ) {
            case .move(let item):
                organizationCandidate = item
            case .unchanged:
                isAlreadyOrganized = true
            case .kept(let item):
                isAlreadyOrganized = true
                keptItem = item
            case .outsideScannedFolder(let year):
                outsideYear = year
                notices.append(FileDateRepairFailure(
                    relativePath: file.relativePath,
                    message: "Belongs in a “\(year)” folder next to the year folder above the scanned folder. "
                        + "Scan the parent folder to move it there."
                ))
            }
            return FileDateScanOutput(
                relativePath: file.relativePath,
                conversionCandidate: conversionCandidate,
                repairItem: repairItem,
                organizationCandidate: organizationCandidate,
                isAlreadyOrganized: isAlreadyOrganized,
                hasUsableDate: FileDateRepairPlanner.oldestPlausibleEvidence(in: evidence) != nil,
                outsideScannedFolderYear: outsideYear,
                keptItem: keptItem,
                notices: notices,
                failure: nil
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return FileDateScanOutput(
                relativePath: file.relativePath,
                conversionCandidate: conversionCandidate,
                repairItem: nil,
                organizationCandidate: nil,
                isAlreadyOrganized: false,
                hasUsableDate: false,
                outsideScannedFolderYear: nil,
                notices: notices,
                failure: FileDateRepairFailure(relativePath: file.relativePath, message: error.localizedDescription)
            )
        }
    }

    /// Hidden files written next to media by interrupted operations. They are never scanned
    /// as media, but reported so a crash cannot leave an unnoticed copy of a user's file.
    static func leftoverMessage(forHiddenName name: String) -> String? {
        if name.hasPrefix(".date-repair-backup-") {
            return "Backup left by an interrupted date repair. If the file it belongs to is damaged, "
                + "restore it from this copy; otherwise delete it."
        }
        if name.hasPrefix(".image-metadata-") || name.hasPrefix(".video-metadata-") || name.hasPrefix(".metadata-") {
            return "Temporary file left by an interrupted metadata update. It is safe to delete."
        }
        return nil
    }

    private static func enumerateFiles(
        in directory: URL,
        supportedExtensions: Set<String>,
        fileManager: FileManager = .default
    ) throws -> (
        files: [(url: URL, relativePath: String)],
        failures: [FileDateRepairFailure]
    ) {
        let keys: [URLResourceKey] = [
            .isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .isPackageKey
        ]
        var failures: [FileDateRepairFailure] = []
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: keys,
            // Hidden entries are filtered below so leftovers of interrupted repairs can be reported.
            options: [.skipsPackageDescendants],
            errorHandler: { url, error in
                failures.append(
                    FileDateRepairFailure(
                        relativePath: relativePath(for: url, root: directory),
                        message: error.localizedDescription
                    )
                )
                return true
            }
        ) else {
            return ([], [
                FileDateRepairFailure(
                    relativePath: directory.lastPathComponent,
                    message: "The directory could not be enumerated."
                )
            ])
        }

        var files: [(URL, String)] = []
        for case let url as URL in enumerator {
            try Task.checkCancellation()
            do {
                let values = try url.resourceValues(forKeys: Set(keys))
                if url.lastPathComponent.hasPrefix(".") {
                    if values.isDirectory == true {
                        enumerator.skipDescendants()
                    } else if values.isRegularFile == true,
                              let message = leftoverMessage(forHiddenName: url.lastPathComponent) {
                        failures.append(FileDateRepairFailure(
                            relativePath: relativePath(for: url, root: directory),
                            message: message
                        ))
                    }
                    continue
                }
                if values.isSymbolicLink == true || values.isPackage == true {
                    if values.isDirectory == true { enumerator.skipDescendants() }
                    continue
                }
                guard values.isRegularFile == true,
                      FileDateRepairExtensions.supports(url, extensions: supportedExtensions) else {
                    continue
                }
                files.append((url, relativePath(for: url, root: directory)))
            } catch {
                failures.append(
                    FileDateRepairFailure(
                        relativePath: relativePath(for: url, root: directory),
                        message: error.localizedDescription
                    )
                )
            }
        }
        return (files, failures)
    }

    private static func relativePath(for url: URL, root: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(rootPath + "/") else { return url.lastPathComponent }
        return String(path.dropFirst(rootPath.count + 1))
    }
}
