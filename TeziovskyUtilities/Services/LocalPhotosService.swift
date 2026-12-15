import Foundation

// swiftlint:disable file_length
// The service keeps its state `private(set)`, and Swift lets only code in this file write it, so
// the extensions that drive each step stay here instead of in their own files.

@MainActor
@Observable
final class LocalPhotosService {
    private(set) var directory: URL?
    private(set) var conversionItems: [LocalMediaConversionItem] = []
    private(set) var items: [FileDateRepairItem] = []
    private(set) var organizationItems: [LocalMediaOrganizationItem] = []
    private(set) var organizationSkippedCount = 0
    private(set) var keptItems: [LocalMediaKeptItem] = []
    private(set) var replaceablePairs: [LocalMediaReplaceablePair] = []
    private(set) var failures: [FileDateRepairFailure] = []
    private(set) var progress = FileDateRepairProgress()
    private(set) var conversionProgress = FileDateRepairProgress()
    private(set) var organizationProgress = FileDateRepairProgress()
    private(set) var conversionSummary: LocalMediaConversionSummary?
    private(set) var organizationSummary: LocalMediaOrganizationSummary?
    private(set) var isScanning = false
    private(set) var isConverting = false
    private(set) var isRepairing = false
    private(set) var isOrganizing = false
    private(set) var repairedIDs: Set<String> = []
    private(set) var attemptedIDs: Set<String> = []
    private(set) var scannedFileCount = 0
    private(set) var cancellationMessage: String?
    /// How many dates one repair run handles; nil repairs every listed file.
    var chunkSize: Int?

    // Replacing originals with converted copies. The run lives in LocalMediaReplacementRun.swift
    // and writes these three, which is why their setters are internal.
    var isReplacing = false
    var replacementProgress = FileDateRepairProgress()
    var replacementSummary: LocalMediaReplacementSummary?
    /// Builds the replacer for each run; tests swap in a fake Trash and verification.
    @ObservationIgnored
    var makeReplacer: () -> LocalMediaReplacer = { LocalMediaReplacer() }

    @ObservationIgnored
    private var operationTask: Task<Void, Never>?
    private var operationID: UUID?

    var isRunning: Bool { isScanning || isConverting || isRepairing || isOrganizing || isReplacing }

    var workflowStep: LocalPhotosWorkflowStep = .convert

    /// False after a cancelled or failed scan, so empty lists are not shown as "nothing to do".
    private(set) var lastScanCompleted = false
    /// Files the user unticked, per step, keyed by relative path so the choice survives the
    /// automatic rescan after converting or organizing.
    private(set) var excludedPaths: [LocalMediaStep: Set<String>] = [:]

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
            size: chunkSize ?? .max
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
            guard let run = await convert(plannedItems, summary: &summary, operationID: operationID),
                  !Task.isCancelled, self.operationID == operationID else {
                summary.wasCancelled = true
                conversionSummary = summary
                return
            }
            conversionProgress.currentPath = "Refreshing previews…"
            let refresh = await refreshAfterRun(
                in: directory,
                operationID: operationID,
                runFailures: run.failures,
                failurePrefix: "Conversion finished, but previews could not refresh"
            ) {
                conversionItems.removeAll { run.keptSources.contains($0.sourceRelativePath) }
            }
            guard refresh != .superseded else { return }
            summary.wasCancelled = summary.wasCancelled || refresh == .cancelled
            conversionSummary = summary
        }
    }

    /// Converts each item, publishing progress and the running summary. Returns the failures and
    /// the sources kept beside their copies, or nil once the run is cancelled or superseded.
    private func convert(
        _ plannedItems: [LocalMediaConversionItem],
        summary: inout LocalMediaConversionSummary,
        operationID: UUID
    ) async -> (failures: [FileDateRepairFailure], keptSources: Set<String>)? {
        var conversionFailures: [FileDateRepairFailure] = []
        var convertedKeptSources = Set<String>()
        for (index, item) in plannedItems.enumerated() {
            guard !Task.isCancelled, self.operationID == operationID else { return nil }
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
                return nil
            } catch {
                summary.failed += 1
                conversionFailures.append(
                    FileDateRepairFailure(relativePath: item.sourceRelativePath, message: error.localizedDescription)
                )
            }
            conversionProgress.processed = index + 1
            conversionSummary = summary
        }
        return (conversionFailures, convertedKeptSources)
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

extension LocalPhotosService {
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
            guard let moveFailures = await move(plannedItems, summary: &summary, operationID: operationID),
                  !Task.isCancelled, self.operationID == operationID else {
                summary.wasCancelled = true
                organizationSummary = summary
                return
            }
            organizationProgress.currentPath = "Refreshing preview…"
            let refresh = await refreshAfterRun(
                in: directory,
                operationID: operationID,
                runFailures: moveFailures,
                failurePrefix: "Files were organized, but the refresh failed"
            )
            guard refresh != .superseded else { return }
            summary.wasCancelled = summary.wasCancelled || refresh == .cancelled
            organizationSummary = summary
        }
    }

    /// Moves each item, publishing progress and the running summary. Returns the failures, or
    /// nil once the run is cancelled or superseded.
    private func move(
        _ plannedItems: [LocalMediaOrganizationItem],
        summary: inout LocalMediaOrganizationSummary,
        operationID: UUID
    ) async -> [FileDateRepairFailure]? {
        var moveFailures: [FileDateRepairFailure] = []
        for (index, item) in plannedItems.enumerated() {
            guard !Task.isCancelled, self.operationID == operationID else { return nil }
            organizationProgress = FileDateRepairProgress(
                processed: index,
                total: plannedItems.count,
                currentPath: item.sourceRelativePath
            )
            do {
                try await organize(item)
                summary.moved += 1
            } catch is CancellationError {
                return nil
            } catch {
                summary.failed += 1
                moveFailures.append(
                    FileDateRepairFailure(relativePath: item.sourceRelativePath, message: error.localizedDescription)
                )
            }
            organizationProgress.processed = index + 1
            organizationSummary = summary
        }
        return moveFailures
    }

    fileprivate enum RunRefresh {
        case refreshed
        case cancelled
        case superseded
    }

    /// Rescans the folder after a run so every list matches the disk. The run's failures stay
    /// listed before the scan's own; `adjust` runs on the fresh lists.
    fileprivate func refreshAfterRun(
        in directory: URL,
        operationID: UUID,
        runFailures: [FileDateRepairFailure],
        failurePrefix: String,
        adjust: () -> Void = {}
    ) async -> RunRefresh {
        do {
            let refreshed = try await FileDateRepairScanner.scan(
                directory: directory,
                supportedExtensions: FileDateRepairExtensions.parse(AppSettings.localMediaExtensions),
                conversionConfig: AppSettings.localMediaConversionConfig,
                progress: { _ in }
            )
            guard self.operationID == operationID else { return .superseded }
            applyRefreshedScan(refreshed)
            adjust()
            failures = runFailures + refreshed.failures
            return .refreshed
        } catch is CancellationError {
            return .cancelled
        } catch {
            failures = runFailures + [
                FileDateRepairFailure(
                    relativePath: directory.lastPathComponent,
                    message: "\(failurePrefix): \(error.localizedDescription)"
                )
            ]
            return .refreshed
        }
    }
}
