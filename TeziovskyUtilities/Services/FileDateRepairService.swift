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

@MainActor
final class LocalPhotosService: ObservableObject {
    @Published private(set) var directory: URL?
    @Published private(set) var conversionItems: [LocalMediaConversionItem] = []
    @Published private(set) var items: [FileDateRepairItem] = []
    @Published private(set) var organizationItems: [LocalMediaOrganizationItem] = []
    @Published private(set) var organizationSkippedCount = 0
    @Published private(set) var keptItems: [LocalMediaKeptItem] = []
    @Published private(set) var replaceablePairs: [LocalMediaReplaceablePair] = []
    @Published private(set) var failures: [FileDateRepairFailure] = []
    @Published private(set) var progress = FileDateRepairProgress()
    @Published private(set) var conversionProgress = FileDateRepairProgress()
    @Published private(set) var organizationProgress = FileDateRepairProgress()
    @Published private(set) var conversionSummary: LocalMediaConversionSummary?
    @Published private(set) var organizationSummary: LocalMediaOrganizationSummary?
    @Published private(set) var isScanning = false
    @Published private(set) var isConverting = false
    @Published private(set) var isRepairing = false
    @Published private(set) var isOrganizing = false
    @Published private(set) var repairedIDs: Set<String> = []
    @Published private(set) var attemptedIDs: Set<String> = []
    @Published private(set) var scannedFileCount = 0
    @Published private(set) var cancellationMessage: String?
    @Published var chunkSize = 100

    // Replacing originals with converted copies. The run lives in LocalMediaReplacementRun.swift
    // and writes these three, which is why their setters are internal.
    @Published var isReplacing = false
    @Published var replacementProgress = FileDateRepairProgress()
    @Published var replacementSummary: LocalMediaReplacementSummary?
    /// Builds the replacer for each run; tests swap in a fake Trash and verification.
    var makeReplacer: () -> LocalMediaReplacer = { LocalMediaReplacer() }

    private var operationTask: Task<Void, Never>?
    private var operationID: UUID?

    var isRunning: Bool { isScanning || isConverting || isRepairing || isOrganizing || isReplacing }

    @Published var workflowStep: LocalPhotosWorkflowStep = .convert

    /// False after a cancelled or failed scan, so empty lists are not shown as "nothing to do".
    @Published private(set) var lastScanCompleted = false
    /// Files the user unticked, per step, keyed by relative path so the choice survives the
    /// automatic rescan after converting or organizing.
    @Published private(set) var excludedPaths: [LocalMediaStep: Set<String>] = [:]

    var includedConversionItems: [LocalMediaConversionItem] {
        conversionItems.filter { !isExcluded(path: $0.sourceRelativePath, in: .conversion) }
    }

    var includedOrganizationItems: [LocalMediaOrganizationItem] {
        organizationItems.filter { !isExcluded(path: $0.sourceRelativePath, in: .organization) }
    }

    var pendingItems: [FileDateRepairItem] {
        items.filter { !attemptedIDs.contains($0.id) && !isExcluded(path: $0.relativePath, in: .repair) }
    }

    var currentChunk: [FileDateRepairItem] {
        FileDateRepairChunker.next(
            from: items.filter { !isExcluded(path: $0.relativePath, in: .repair) },
            attemptedIDs: attemptedIDs,
            size: chunkSize
        )
    }

    func scan(directory: URL) {
        cancel()
        clearSupersededRunFlags()
        if directory.standardizedFileURL != self.directory?.standardizedFileURL {
            excludedPaths = [:]
        }
        resetResults()
        workflowStep = .convert
        self.directory = directory
        isScanning = true
        cancellationMessage = nil
        let extensions = FileDateRepairExtensions.parse(AppSettings.localMediaExtensions)
        let conversionConfig = AppSettings.localMediaConversionConfig
        let operationID = UUID()
        self.operationID = operationID

        operationTask = Task { [weak self] in
            guard let self else { return }
            let didAccess = directory.startAccessingSecurityScopedResource()
            defer {
                if didAccess { directory.stopAccessingSecurityScopedResource() }
                if self.operationID == operationID {
                    isScanning = false
                    operationTask = nil
                    self.operationID = nil
                }
            }

            do {
                let result = try await FileDateRepairScanner.scan(
                    directory: directory,
                    supportedExtensions: extensions,
                    conversionConfig: conversionConfig
                ) { progress in
                    await MainActor.run {
                        if self.operationID == operationID {
                            self.progress = progress
                        }
                    }
                }
                try Task.checkCancellation()
                guard self.operationID == operationID else { return }
                conversionItems = result.conversionItems
                items = result.items
                organizationItems = result.organizationItems
                organizationSkippedCount = result.organizationSkippedCount
                keptItems = result.keptItems
                replaceablePairs = result.replaceablePairs
                failures = result.failures
                scannedFileCount = result.scannedFileCount
                lastScanCompleted = true
            } catch is CancellationError {
                return
            } catch {
                guard self.operationID == operationID else { return }
                failures.append(
                    FileDateRepairFailure(
                        relativePath: directory.lastPathComponent,
                        message: error.localizedDescription
                    )
                )
            }
        }
    }

    func repairCurrentChunk() {
        repair(items: currentChunk)
    }

    func repairAll() {
        repair(items: pendingItems)
    }

    private func repair(items chunk: [FileDateRepairItem]) {
        guard !isRunning, !chunk.isEmpty, let directory else { return }
        isRepairing = true
        cancellationMessage = nil
        progress = FileDateRepairProgress(total: chunk.count)
        let operationID = UUID()
        self.operationID = operationID

        operationTask = Task { [weak self] in
            guard let self else { return }
            let didAccess = directory.startAccessingSecurityScopedResource()
            defer {
                if didAccess { directory.stopAccessingSecurityScopedResource() }
                if self.operationID == operationID {
                    isRepairing = false
                    operationTask = nil
                    self.operationID = nil
                }
            }

            for (index, item) in chunk.enumerated() {
                guard !Task.isCancelled, self.operationID == operationID else { return }
                progress = FileDateRepairProgress(
                    processed: index,
                    total: chunk.count,
                    currentPath: item.relativePath
                )
                do {
                    try await FileDateRepairExecutor.repair(item)
                    guard self.operationID == operationID else { return }
                    repairedIDs.insert(item.id)
                } catch is CancellationError {
                    return
                } catch {
                    guard self.operationID == operationID else { return }
                    failures.append(
                        FileDateRepairFailure(relativePath: item.relativePath, message: error.localizedDescription)
                    )
                }
                attemptedIDs.insert(item.id)
                progress.processed = index + 1
            }

            await refreshOrganizationPreview(in: directory, operationID: operationID)
        }
    }

    func organizeAll() {
        let plannedItems = includedOrganizationItems
        guard !isRunning, !plannedItems.isEmpty, let directory else { return }
        let skippedCount = organizationSkippedCount
        isOrganizing = true
        cancellationMessage = nil
        organizationSummary = LocalMediaOrganizationSummary(
            skipped: skippedCount,
            total: plannedItems.count
        )
        organizationProgress = FileDateRepairProgress(total: plannedItems.count)
        let operationID = UUID()
        self.operationID = operationID

        operationTask = Task { [weak self] in
            guard let self else { return }
            let didAccess = directory.startAccessingSecurityScopedResource()
            defer {
                if didAccess { directory.stopAccessingSecurityScopedResource() }
                if self.operationID == operationID {
                    isOrganizing = false
                    operationTask = nil
                    self.operationID = nil
                    workflowStep = .complete
                }
            }

            var summary = LocalMediaOrganizationSummary(
                skipped: skippedCount,
                total: plannedItems.count
            )
            var moveFailures: [FileDateRepairFailure] = []
            for (index, item) in plannedItems.enumerated() {
                guard !Task.isCancelled, self.operationID == operationID else {
                    summary.wasCancelled = true
                    organizationSummary = summary
                    return
                }
                organizationProgress = FileDateRepairProgress(
                    processed: index,
                    total: plannedItems.count,
                    currentPath: item.sourceRelativePath
                )
                do {
                    try await organize(item)
                    summary.moved += 1
                } catch is CancellationError {
                    summary.wasCancelled = true
                    organizationSummary = summary
                    return
                } catch {
                    summary.failed += 1
                    moveFailures.append(
                        FileDateRepairFailure(
                            relativePath: item.sourceRelativePath,
                            message: error.localizedDescription
                        )
                    )
                }
                organizationProgress.processed = index + 1
                organizationSummary = summary
            }

            guard !Task.isCancelled, self.operationID == operationID else {
                summary.wasCancelled = true
                organizationSummary = summary
                return
            }
            organizationProgress.currentPath = "Refreshing preview…"
            do {
                let extensions = FileDateRepairExtensions.parse(AppSettings.localMediaExtensions)
                let refreshed = try await FileDateRepairScanner.scan(
                    directory: directory,
                    supportedExtensions: extensions,
                    conversionConfig: AppSettings.localMediaConversionConfig,
                    progress: { _ in }
                )
                guard self.operationID == operationID else { return }
                conversionItems = refreshed.conversionItems
                items = refreshed.items
                organizationItems = refreshed.organizationItems
                organizationSkippedCount = refreshed.organizationSkippedCount
                keptItems = refreshed.keptItems
                replaceablePairs = refreshed.replaceablePairs
                failures = moveFailures + refreshed.failures
                scannedFileCount = refreshed.scannedFileCount
            } catch is CancellationError {
                summary.wasCancelled = true
            } catch {
                moveFailures.append(
                    FileDateRepairFailure(
                        relativePath: directory.lastPathComponent,
                        message: "Files were organized, but the refresh failed: \(error.localizedDescription)"
                    )
                )
                failures = moveFailures
            }
            organizationSummary = summary
        }
    }

    func cancel() {
        guard isRunning else { return }
        if isScanning {
            cancellationMessage = "Scan cancelled. Rescan the folder to refresh the previews."
        } else if isConverting {
            cancellationMessage = "Conversion cancelled. Completed conversions were kept."
        } else if isRepairing {
            cancellationMessage = "Repair cancelled. Files completed before cancellation remain repaired."
        } else if isReplacing {
            cancellationMessage = "Replacement cancelled. Originals replaced before cancellation stay in the Trash. "
                + "Rescan the folder to refresh the previews."
        } else {
            cancellationMessage = "Organization cancelled. Files moved before cancellation remain organized."
        }
        operationTask?.cancel()
    }

    private func resetResults() {
        lastScanCompleted = false
        conversionItems = []
        items = []
        organizationItems = []
        organizationSkippedCount = 0
        keptItems = []
        replaceablePairs = []
        failures = []
        progress = FileDateRepairProgress()
        conversionProgress = FileDateRepairProgress()
        organizationProgress = FileDateRepairProgress()
        conversionSummary = nil
        organizationSummary = nil
        replacementProgress = FileDateRepairProgress()
        replacementSummary = nil
        repairedIDs = []
        attemptedIDs = []
        scannedFileCount = 0
    }

    private func organize(_ item: LocalMediaOrganizationItem) async throws {
        try await LocalMediaOrganizer.move(item)
    }
}

extension LocalPhotosService {
    func clearProcessed() {
        guard !isRunning, !repairedIDs.isEmpty else { return }
        items.removeAll { repairedIDs.contains($0.id) }
        repairedIDs = []
        attemptedIDs = attemptedIDs.intersection(Set(items.map(\.id)))
    }

    func reset() {
        cancel()
        workflowStep = .convert
        directory = nil
        resetResults()
        cancellationMessage = nil
    }
}

extension LocalPhotosService {
    /// Repaired dates can change where Organize puts a file. The Dates list keeps its results;
    /// only the Organize preview is rebuilt from disk.
    fileprivate func refreshOrganizationPreview(in directory: URL, operationID: UUID) async {
        guard !Task.isCancelled, self.operationID == operationID else { return }
        progress.currentPath = "Refreshing preview…"
        defer { progress.currentPath = "" }
        do {
            let refreshed = try await FileDateRepairScanner.scan(
                directory: directory,
                supportedExtensions: FileDateRepairExtensions.parse(AppSettings.localMediaExtensions),
                conversionConfig: AppSettings.localMediaConversionConfig,
                progress: { _ in }
            )
            guard self.operationID == operationID else { return }
            organizationItems = refreshed.organizationItems
            organizationSkippedCount = refreshed.organizationSkippedCount
            keptItems = refreshed.keptItems
            replaceablePairs = refreshed.replaceablePairs
        } catch is CancellationError {
            return
        } catch {
            guard self.operationID == operationID else { return }
            failures.append(FileDateRepairFailure(
                relativePath: directory.lastPathComponent,
                message: "Dates were repaired, but the Organize preview could not refresh: "
                    + error.localizedDescription
            ))
        }
    }
}

extension LocalPhotosService {
    func convertAll() {
        let plannedItems = includedConversionItems
        guard !isRunning, !plannedItems.isEmpty, let directory else { return }
        isConverting = true
        cancellationMessage = nil
        replacementSummary = nil
        conversionSummary = LocalMediaConversionSummary(total: plannedItems.count)
        conversionProgress = FileDateRepairProgress(total: plannedItems.count)
        let operationID = UUID()
        self.operationID = operationID

        operationTask = Task { [weak self] in
            guard let self else { return }
            let didAccess = directory.startAccessingSecurityScopedResource()
            defer {
                if didAccess { directory.stopAccessingSecurityScopedResource() }
                if self.operationID == operationID {
                    isConverting = false
                    operationTask = nil
                    self.operationID = nil
                    workflowStep = .repair
                }
            }

            var summary = LocalMediaConversionSummary(total: plannedItems.count)
            var conversionFailures: [FileDateRepairFailure] = []
            var convertedKeptSources = Set<String>()
            for (index, item) in plannedItems.enumerated() {
                guard !Task.isCancelled, self.operationID == operationID else {
                    summary.wasCancelled = true
                    conversionSummary = summary
                    return
                }
                conversionProgress = FileDateRepairProgress(
                    processed: index,
                    total: plannedItems.count,
                    currentPath: item.sourceRelativePath
                )
                do {
                    try await LocalMediaConverter.convert(item)
                    summary.converted += 1
                    if item.keepOriginal {
                        convertedKeptSources.insert(item.sourceRelativePath)
                    }
                } catch is CancellationError {
                    summary.wasCancelled = true
                    conversionSummary = summary
                    return
                } catch {
                    summary.failed += 1
                    conversionFailures.append(
                        FileDateRepairFailure(
                            relativePath: item.sourceRelativePath,
                            message: error.localizedDescription
                        )
                    )
                }
                conversionProgress.processed = index + 1
                conversionSummary = summary
            }

            guard !Task.isCancelled, self.operationID == operationID else {
                summary.wasCancelled = true
                conversionSummary = summary
                return
            }
            conversionProgress.currentPath = "Refreshing previews…"
            do {
                let refreshed = try await FileDateRepairScanner.scan(
                    directory: directory,
                    supportedExtensions: FileDateRepairExtensions.parse(AppSettings.localMediaExtensions),
                    conversionConfig: AppSettings.localMediaConversionConfig,
                    progress: { _ in }
                )
                guard self.operationID == operationID else { return }
                applyRefreshedScan(refreshed)
                conversionItems.removeAll { convertedKeptSources.contains($0.sourceRelativePath) }
                failures = conversionFailures + failures
            } catch is CancellationError {
                summary.wasCancelled = true
            } catch {
                conversionFailures.append(
                    FileDateRepairFailure(
                        relativePath: directory.lastPathComponent,
                        message: "Conversion finished, but previews could not refresh: \(error.localizedDescription)"
                    )
                )
                failures = conversionFailures
            }
            conversionSummary = summary
        }
    }
}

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

extension LocalPhotosService {
    func setExcluded(_ excluded: Bool, path: String, in step: LocalMediaStep) {
        if excluded {
            excludedPaths[step, default: []].insert(path)
        } else {
            excludedPaths[step]?.remove(path)
        }
    }

    /// Bulk form for a folder row; publishes a single change however many paths there are.
    func setExcluded(_ excluded: Bool, paths: [String], in step: LocalMediaStep) {
        var set = excludedPaths[step] ?? []
        if excluded {
            set.formUnion(paths)
        } else {
            set.subtract(paths)
        }
        guard set != (excludedPaths[step] ?? []) else { return }
        excludedPaths[step] = set
    }

    func isExcluded(path: String, in step: LocalMediaStep) -> Bool {
        excludedPaths[step]?.contains(path) ?? false
    }

    func selection(of paths: [String], in step: LocalMediaStep) -> LocalMediaFolderSelection {
        guard let excluded = excludedPaths[step], !excluded.isEmpty else { return .all }
        var sawIncluded = false
        var sawExcluded = false
        for path in paths {
            if excluded.contains(path) {
                sawExcluded = true
            } else {
                sawIncluded = true
            }
            if sawIncluded, sawExcluded { return .some }
        }
        return sawExcluded ? .none : .all
    }
}

/// Helpers for operations defined in other files (LocalMediaReplacementRun.swift).
extension LocalPhotosService {
    /// Starts `work` as the current operation, superseding any earlier one. `finish` runs when
    /// it ends, unless a newer operation took over meanwhile.
    func startOperation(
        finish: @escaping @MainActor () -> Void,
        work: @escaping @MainActor (UUID) async -> Void
    ) {
        let operationID = UUID()
        self.operationID = operationID
        operationTask = Task { [weak self] in
            await work(operationID)
            guard let self, self.operationID == operationID else { return }
            finish()
            operationTask = nil
            self.operationID = nil
        }
    }

    func isCurrentOperation(_ operationID: UUID) -> Bool {
        self.operationID == operationID
    }

    /// A new scan supersedes the running operation, whose own cleanup then no longer runs.
    fileprivate func clearSupersededRunFlags() {
        isConverting = false
        isRepairing = false
        isOrganizing = false
        isReplacing = false
    }

    /// Takes every list from a fresh scan, as after converting.
    func applyRefreshedScan(_ refreshed: FileDateScanResult) {
        conversionItems = refreshed.conversionItems
        items = refreshed.items
        organizationItems = refreshed.organizationItems
        organizationSkippedCount = refreshed.organizationSkippedCount
        keptItems = refreshed.keptItems
        replaceablePairs = refreshed.replaceablePairs
        failures = refreshed.failures
        scannedFileCount = refreshed.scannedFileCount
    }

    /// Drops pairs that a cancelled replacement already handled, when no rescan follows.
    func removeReplaceablePairs(_ paths: Set<String>) {
        replaceablePairs.removeAll { paths.contains($0.originalRelativePath) }
    }

    func appendFailure(_ failure: FileDateRepairFailure) {
        failures.append(failure)
    }

    func clearCancellationMessage() {
        cancellationMessage = nil
    }
}

extension LocalPhotosService {
    func failureMessage(for itemID: String) -> String? {
        failures.last(where: { $0.relativePath == itemID })?.message
    }

    /// What is running, for "blocked while …" banners; nil when idle.
    var activityTitle: String? {
        if isScanning { return "Scanning" }
        if isConverting { return "Converting media" }
        if isRepairing { return "Repairing dates" }
        if isOrganizing { return "Organizing files" }
        if isReplacing { return "Replacing originals" }
        return nil
    }
}
