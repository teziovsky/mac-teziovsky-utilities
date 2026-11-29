import Foundation
import UniformTypeIdentifiers

/// Classifies files as media using UniformTypeIdentifiers.
enum MediaFileClassifier {
    /// Video containers recognised by extension even when no installed app declares a UTI
    /// for them (e.g. MKV without IINA/VLC), so classification does not depend on the Mac.
    static let knownVideoExtensions: Set<String> = [
        "3gp", "avi", "flv", "m2ts", "m4v", "mkv", "mov", "mp4", "mpeg", "mpg", "mts", "mxf",
        "ogv", "qt", "vob", "webm", "wmv"
    ]

    static func isMedia(_ filename: String) -> Bool {
        if isVideo(filename) { return true }
        guard let type = utType(for: filename) else { return false }
        return type.conforms(to: .image)
            || type.conforms(to: .movie)
            || type.conforms(to: .audiovisualContent)
    }

    /// Movies and video streams only. `.audiovisualContent` is deliberately not used: it also
    /// matches pure audio (wav, m4a), which must not be treated or compressed as video.
    static func isVideo(_ filename: String) -> Bool {
        let ext = (filename as NSString).pathExtension
        return isVideo(fileExtension: ext, type: utType(for: filename))
    }

    static func isVideo(fileExtension: String, type: UTType?) -> Bool {
        if knownVideoExtensions.contains(fileExtension.lowercased()) { return true }
        guard let type else { return false }
        return type.conforms(to: .movie) || type.conforms(to: .video)
    }

    private static func utType(for filename: String) -> UTType? {
        let ext = (filename as NSString).pathExtension
        guard !ext.isEmpty else { return nil }
        return UTType(filenameExtension: ext)
    }
}

@MainActor
final class DroneFinalizer: ObservableObject {
    /// A single reversible filesystem change recorded so a step can be undone.
    private enum ReversibleOp {
        case restoreFile(target: URL, backup: URL)
        case restoreDates(url: URL, creation: Date?, modification: Date?)
        case move(from: URL, to: URL)
        case untrash(original: URL, trashed: URL)
    }

    private struct StepRecord {
        let step: DroneFinalizeStep
        let ops: [ReversibleOp]
    }

    @Published private(set) var step: DroneFinalizeStep = .merge
    @Published private(set) var plan: DroneFinalizePlan?
    @Published private(set) var pairMetadata: [DronePairMetadata] = []
    @Published private(set) var previewError: String?
    @Published private(set) var isRunning = false
    @Published private(set) var statusMessage: String?
    @Published private(set) var failures: [OrganizeFailure] = []
    @Published private(set) var canUndo = false
    @Published private(set) var projectDirectoryPath: String?

    private(set) var config: DroneFinalizeConfig = .default
    private var projectDirectory: URL?
    private var undoStack: [StepRecord] = []
    private var backupDirectory: URL?
    private let trashItem: (URL) throws -> URL?

    /// `trash` moves an item to the Trash and returns its new location (injectable for tests).
    init(trash: @escaping (URL) throws -> URL? = DroneFinalizer.moveToSystemTrash) {
        trashItem = trash
    }

    nonisolated static func moveToSystemTrash(_ url: URL) throws -> URL? {
        var resultingURL: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
        return resultingURL as URL?
    }

    var hasProject: Bool { projectDirectory != nil }

    // MARK: - Setup

    func loadProject(projectDirectory: URL, config: DroneFinalizeConfig) {
        reset(keepingProject: false)
        self.config = config
        self.projectDirectory = projectDirectory
        projectDirectoryPath = projectDirectory.path

        let didAccess = projectDirectory.startAccessingSecurityScopedResource()
        defer { if didAccess { projectDirectory.stopAccessingSecurityScopedResource() } }

        let exportDir = projectDirectory.appendingPathComponent(config.exportDirectoryName, isDirectory: true)
        guard isDirectory(exportDir) else {
            previewError = "No “\(config.exportDirectoryName)” folder found in the selected project folder."
            return
        }

        do {
            let files = try DroneMediaPaths.regularFiles(relativeTo: exportDir)
            let plan = DroneFinalizePlanBuilder.makePlan(
                exportFiles: files,
                config: config,
                isMedia: { MediaFileClassifier.isMedia($0) }
            )
            self.plan = plan
            pairMetadata = plan.matchedPairs.map { pair in
                DronePairMetadata(
                    id: pair.compressedRelativePath,
                    sourceName: pair.sourceRelativePath,
                    compressedName: pair.compressedRelativePath,
                    finalName: pair.finalRelativePath,
                    isVideo: MediaFileClassifier.isVideo((pair.compressedRelativePath as NSString).lastPathComponent)
                )
            }
            step = .merge
            loadMetadata()
        } catch {
            previewError = error.localizedDescription
        }
    }

    func reset(keepingProject: Bool = false) {
        cleanUpBackups()
        if !keepingProject {
            projectDirectory = nil
            projectDirectoryPath = nil
        }
        plan = nil
        pairMetadata = []
        previewError = nil
        statusMessage = nil
        failures = []
        undoStack = []
        canUndo = false
        isRunning = false
        step = .merge
        if !keepingProject {
            config = .default
        }
    }

    func reset() {
        reset(keepingProject: false)
    }

    private func loadMetadata() {
        guard let project = projectDirectory, let plan else { return }
        let exportDir = project.appendingPathComponent(config.exportDirectoryName, isDirectory: true)
        let pairs = plan.matchedPairs
        Task {
            let didAccess = project.startAccessingSecurityScopedResource()
            defer { if didAccess { project.stopAccessingSecurityScopedResource() } }
            for pair in pairs {
                let fileName = (pair.compressedRelativePath as NSString).lastPathComponent
                let isVideo = MediaFileClassifier.isVideo(fileName)
                let original = await MediaMetadataReader.read(
                    url: exportDir.appendingPathComponent(pair.sourceRelativePath),
                    isVideo: MediaFileClassifier.isVideo((pair.sourceRelativePath as NSString).lastPathComponent)
                )
                let compressed = await MediaMetadataReader.read(
                    url: exportDir.appendingPathComponent(pair.compressedRelativePath),
                    isVideo: isVideo
                )
                if let index = pairMetadata.firstIndex(where: { $0.id == pair.compressedRelativePath }) {
                    pairMetadata[index].original = original
                    pairMetadata[index].compressed = compressed
                }
            }
        }
    }

    // MARK: - Steps

    func performCurrentStep() {
        switch step {
        case .merge: performMerge()
        case .cleanup: performCleanup()
        case .flatten: performFlatten()
        case .done: break
        }
    }

    private func performMerge() {
        guard step == .merge, let project = projectDirectory, let plan else { return }
        let exportDir = project.appendingPathComponent(config.exportDirectoryName, isDirectory: true)

        run { [self] in
            var ops: [ReversibleOp] = []
            var issues: [OrganizeFailure] = []
            let fileManager = FileManager.default

            for pair in plan.matchedPairs {
                statusMessage = "Merging \(pair.compressedRelativePath)…"
                let sourceURL = exportDir.appendingPathComponent(pair.sourceRelativePath)
                let compressedURL = exportDir.appendingPathComponent(pair.compressedRelativePath)
                let fileName = (pair.compressedRelativePath as NSString).lastPathComponent

                if MediaFileClassifier.isVideo(fileName) {
                    do {
                        let backupURL = try await makeBackup(of: compressedURL, fileManager: fileManager)
                        ops.append(.restoreFile(target: compressedURL, backup: backupURL))
                        try await VideoMetadataTransfer.transfer(from: sourceURL, to: compressedURL)
                    } catch {
                        issues.append(OrganizeFailure(
                            filename: pair.compressedRelativePath,
                            message: "Container metadata not copied (\(error.localizedDescription)); file dates still applied."
                        ))
                    }
                } else if let values = try? compressedURL.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey]) {
                    ops.append(.restoreDates(url: compressedURL, creation: values.creationDate, modification: values.contentModificationDate))
                }

                do {
                    try FileDatePreservation.copyFileDates(from: sourceURL, to: compressedURL)
                } catch {
                    issues.append(OrganizeFailure(filename: pair.compressedRelativePath, message: error.localizedDescription))
                }
            }

            failures = issues
            pushUndo(step: .merge, ops: ops)
            advance(to: .cleanup)
        }
    }

    private func performCleanup() {
        guard step == .cleanup, let project = projectDirectory, let plan else { return }
        let exportDir = project.appendingPathComponent(config.exportDirectoryName, isDirectory: true)

        run { [self] in
            var ops: [ReversibleOp] = []
            var issues: [OrganizeFailure] = []
            let fileManager = FileManager.default

            for pair in plan.matchedPairs {
                statusMessage = "Removing \(pair.sourceRelativePath)…"
                let sourceURL = exportDir.appendingPathComponent(pair.sourceRelativePath)
                let compressedURL = exportDir.appendingPathComponent(pair.compressedRelativePath)
                let finalURL = exportDir.appendingPathComponent(pair.finalRelativePath)
                let verification = await verifyCompressedCopy(of: pair, compressed: compressedURL, original: sourceURL)
                if let note = verification.note {
                    issues.append(note)
                }
                guard verification.canReplaceOriginal else { continue }
                do {
                    if let trashed = try trash(sourceURL, fileManager: fileManager) {
                        ops.append(.untrash(original: sourceURL, trashed: trashed))
                    }
                    try fileManager.moveItem(at: compressedURL, to: finalURL)
                    ops.append(.move(from: compressedURL, to: finalURL))
                } catch {
                    issues.append(OrganizeFailure(filename: pair.compressedRelativePath, message: error.localizedDescription))
                }
            }

            for item in plan.unmatchedCompressed {
                statusMessage = "Renaming \(item.originalRelativePath)…"
                let originalURL = exportDir.appendingPathComponent(item.originalRelativePath)
                let finalURL = exportDir.appendingPathComponent(item.finalRelativePath)
                do {
                    try fileManager.moveItem(at: originalURL, to: finalURL)
                    ops.append(.move(from: originalURL, to: finalURL))
                } catch {
                    issues.append(OrganizeFailure(filename: item.originalRelativePath, message: error.localizedDescription))
                }
            }

            failures = issues
            pushUndo(step: .cleanup, ops: ops)
            advance(to: .flatten)
        }
    }

    private func performFlatten() {
        guard step == .flatten, let project = projectDirectory, let plan else { return }
        let exportDir = project.appendingPathComponent(config.exportDirectoryName, isDirectory: true)
        let rawDir = project.appendingPathComponent(config.rawDirectoryName, isDirectory: true)

        run { [self] in
            var ops: [ReversibleOp] = []
            var issues: [OrganizeFailure] = []
            let fileManager = FileManager.default

            for relativePath in plan.finalMediaNames.sorted() {
                let fromURL = exportDir.appendingPathComponent(relativePath)
                guard fileManager.fileExists(atPath: fromURL.path) else { continue }
                statusMessage = "Moving \(relativePath)…"
                let destination = DroneMediaPaths.flattenDestination(
                    project: project,
                    relativeMediaPath: relativePath,
                    config: config,
                    fileManager: fileManager
                )
                do {
                    try ensureParentExists(of: destination, fileManager: fileManager)
                    try fileManager.moveItem(at: fromURL, to: destination)
                    ops.append(.move(from: fromURL, to: destination))
                } catch {
                    issues.append(OrganizeFailure(filename: relativePath, message: error.localizedDescription))
                }
            }

            if !config.keepRawAfterFinalize, fileManager.fileExists(atPath: rawDir.path) {
                statusMessage = "Moving \(config.rawDirectoryName)/ to Trash…"
                do {
                    if let trashed = try trash(rawDir, fileManager: fileManager) {
                        ops.append(.untrash(original: rawDir, trashed: trashed))
                    }
                } catch {
                    issues.append(OrganizeFailure(filename: config.rawDirectoryName, message: error.localizedDescription))
                }
            }

            if fileManager.fileExists(atPath: exportDir.path) {
                trashExportDirectoryIfEmpty(exportDir, ops: &ops, issues: &issues, fileManager: fileManager)
            }

            failures = issues
            pushUndo(step: .flatten, ops: ops)
            advance(to: .done)
        }
    }

    /// Only an emptied export folder goes to the Trash. Anything still inside (non-media files,
    /// conflicts, failed moves) was never shown as "will be deleted", so the folder is kept.
    private func trashExportDirectoryIfEmpty(
        _ exportDir: URL,
        ops: inout [ReversibleOp],
        issues: inout [OrganizeFailure],
        fileManager: FileManager
    ) {
        let remaining = (try? DroneMediaPaths.regularFiles(relativeTo: exportDir)) ?? []
        guard remaining.isEmpty else {
            let listed = remaining.prefix(5).joined(separator: ", ")
            let more = remaining.count > 5 ? " and \(remaining.count - 5) more" : ""
            issues.append(OrganizeFailure(
                filename: "\(config.exportDirectoryName)/",
                message: "Kept because it still contains \(listed)\(more)."
            ))
            return
        }
        statusMessage = "Moving \(config.exportDirectoryName)/ to Trash…"
        do {
            if let trashed = try trash(exportDir, fileManager: fileManager) {
                ops.append(.untrash(original: exportDir, trashed: trashed))
            }
        } catch {
            issues.append(OrganizeFailure(filename: config.exportDirectoryName, message: error.localizedDescription))
        }
    }

    /// Guards the destructive cleanup: a video original is only trashed when its compressed
    /// copy is a complete, playable file.
    private func verifyCompressedCopy(
        of pair: DroneMatchedPair,
        compressed: URL,
        original: URL
    ) async -> (canReplaceOriginal: Bool, note: OrganizeFailure?) {
        guard MediaFileClassifier.isVideo((pair.compressedRelativePath as NSString).lastPathComponent) else {
            return (true, nil)
        }
        statusMessage = "Verifying \(pair.compressedRelativePath)…"
        switch await CompressedVideoVerifier.verify(compressed: compressed, original: original) {
        case .valid:
            return (true, nil)
        case .unverifiable(let reason):
            return (true, OrganizeFailure(filename: pair.compressedRelativePath, message: reason))
        case .invalid(let reason):
            return (false, OrganizeFailure(filename: pair.compressedRelativePath, message: "Original kept: \(reason)"))
        }
    }

    // MARK: - Undo

    func goBack() {
        guard let record = undoStack.last, !isRunning else { return }

        run { [self] in
            var issues: [OrganizeFailure] = []
            var failedOps: [ReversibleOp] = []
            for op in record.ops.reversed() {
                do {
                    try await reverse(op)
                } catch {
                    failedOps.insert(op, at: 0)
                    issues.append(OrganizeFailure(filename: "", message: "Could not undo: \(error.localizedDescription)"))
                }
            }
            failures = issues
            undoStack.removeLast()
            guard failedOps.isEmpty else {
                // Half reverted: stay on this step and keep what failed undoable, so the step
                // isn't re-run on a mixed project and its backups aren't thrown away.
                undoStack.append(StepRecord(step: record.step, ops: failedOps))
                canUndo = true
                statusMessage = "Could not fully revert \(record.step.shortTitle). Fix the problem, then undo again."
                return
            }
            canUndo = !undoStack.isEmpty
            statusMessage = "Reverted \(record.step.shortTitle)."
            step = record.step
            if step == .merge { loadMetadata() }
        }
    }

    private func reverse(_ op: ReversibleOp) async throws {
        let fileManager = FileManager.default
        switch op {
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
            try ensureParentExists(of: from, fileManager: fileManager)
            try fileManager.moveItem(at: to, to: from)
        case let .untrash(original, trashed):
            try ensureParentExists(of: original, fileManager: fileManager)
            try fileManager.moveItem(at: trashed, to: original)
        }
    }

    // MARK: - Helpers

    private func run(_ work: @escaping () async -> Void) {
        guard !isRunning else { return }
        isRunning = true
        failures = []
        statusMessage = nil
        let project = projectDirectory
        Task {
            let didAccess = project?.startAccessingSecurityScopedResource() ?? false
            await work()
            if didAccess { project?.stopAccessingSecurityScopedResource() }
            statusMessage = nil
            isRunning = false
        }
    }

    private func advance(to next: DroneFinalizeStep) {
        step = next
    }

    private func pushUndo(step: DroneFinalizeStep, ops: [ReversibleOp]) {
        undoStack.append(StepRecord(step: step, ops: ops))
        canUndo = true
    }

    /// Copies off the main actor: a compressed 4K export can be gigabytes, and the copy is a
    /// full one when the project sits on an external drive.
    private func makeBackup(of url: URL, fileManager: FileManager) async throws -> URL {
        let directory = try backupDir(fileManager: fileManager)
        let backupURL = directory.appendingPathComponent("\(UUID().uuidString)-\(url.lastPathComponent)")
        try await Task.detached(priority: .userInitiated) {
            try FileManager.default.copyItem(at: url, to: backupURL)
        }.value
        return backupURL
    }

    private func backupDir(fileManager: FileManager) throws -> URL {
        if let backupDirectory { return backupDirectory }
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent("dronefinalize-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        backupDirectory = directory
        return directory
    }

    private func cleanUpBackups() {
        if let backupDirectory {
            try? FileManager.default.removeItem(at: backupDirectory)
            self.backupDirectory = nil
        }
    }

    private func trash(_ url: URL, fileManager: FileManager) throws -> URL? {
        try trashItem(url)
    }

    private func ensureParentExists(of url: URL, fileManager: FileManager) throws {
        let parent = url.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: parent.path) {
            try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
        }
    }

    private func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }
}
