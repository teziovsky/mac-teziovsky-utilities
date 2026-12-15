import Foundation

enum DroneProjectLayoutMode: Equatable, Sendable {
    case flat
    case oriented(vertical: Bool, horizontal: Bool)
}

/// A folder the project can have, and whether it is there.
struct DroneLayoutFolder: Identifiable, Equatable, Sendable {
    enum State: Equatable, Sendable {
        case found
        /// Required: the workflow can't start without it.
        case missing
        case missingOptional
    }

    var id: String { path }
    let path: String
    let state: State
}

struct DroneProjectValidationResult: Equatable, Sendable {
    enum Status: Equatable, Sendable {
        case valid
        case validWithWarnings
        case invalid
    }

    let status: Status
    let layoutMode: DroneProjectLayoutMode?
    let messages: [String]
    let folders: [DroneLayoutFolder]

    var canContinue: Bool {
        status == .valid || status == .validWithWarnings
    }
}

enum DroneProjectValidator {
    static func validate(projectDirectory: URL, config: DroneFinalizeConfig) -> DroneProjectValidationResult {
        let fileManager = FileManager.default
        let rawDir = projectDirectory.appendingPathComponent(config.rawDirectoryName, isDirectory: true)
        let exportDir = projectDirectory.appendingPathComponent(config.exportDirectoryName, isDirectory: true)
        let hasRaw = isDirectory(rawDir, fileManager: fileManager)
        let hasExport = isDirectory(exportDir, fileManager: fileManager)
        let found = OrientationFolders(raw: rawDir, export: exportDir, config: config) {
            isDirectory($0, fileManager: fileManager)
        }
        let folders = layoutFolders(hasRaw: hasRaw, hasExport: hasExport, found: found, config: config)

        guard hasRaw, hasExport else {
            let missing = [(hasRaw, config.rawDirectoryName), (hasExport, config.exportDirectoryName)]
                .filter { !$0.0 }
                .map { "Missing required “\($0.1)/” folder." }
            return DroneProjectValidationResult(
                status: .invalid, layoutMode: nil, messages: missing, folders: folders
            )
        }

        let layoutMode: DroneProjectLayoutMode = found.isUsed
            ? .oriented(vertical: found.rawVertical || found.exportVertical,
                        horizontal: found.rawHorizontal || found.exportHorizontal)
            : .flat
        let messages = found.isUsed ? orientationMismatches(found, config: config) : []
        return DroneProjectValidationResult(
            status: messages.isEmpty ? .valid : .validWithWarnings,
            layoutMode: layoutMode,
            messages: messages,
            folders: folders
        )
    }

    /// The export side's orientation folders always show; the raw side's only once the project uses them.
    private static func layoutFolders(
        hasRaw: Bool, hasExport: Bool, found: OrientationFolders, config: DroneFinalizeConfig
    ) -> [DroneLayoutFolder] {
        let (raw, export) = (config.rawDirectoryName, config.exportDirectoryName)
        let (vertical, horizontal) = (config.verticalDirectoryName, config.horizontalDirectoryName)
        func optional(_ path: String, _ exists: Bool) -> DroneLayoutFolder {
            DroneLayoutFolder(path: path, state: exists ? .found : .missingOptional)
        }
        var folders = [DroneLayoutFolder(path: raw, state: hasRaw ? .found : .missing)]
        if found.rawVertical || found.exportVertical {
            folders.append(optional("\(raw)/\(vertical)", found.rawVertical))
        }
        if found.rawHorizontal || found.exportHorizontal {
            folders.append(optional("\(raw)/\(horizontal)", found.rawHorizontal))
        }
        folders.append(DroneLayoutFolder(path: export, state: hasExport ? .found : .missing))
        folders.append(optional("\(export)/\(vertical)", found.exportVertical))
        folders.append(optional("\(export)/\(horizontal)", found.exportHorizontal))
        return folders
    }

    static func createMissingOrientationDirectories(
        projectDirectory: URL,
        config: DroneFinalizeConfig,
        layoutMode: DroneProjectLayoutMode
    ) throws {
        guard case let .oriented(needsVertical, needsHorizontal) = layoutMode else { return }
        let fileManager = FileManager.default
        let roots = [
            projectDirectory.appendingPathComponent(config.rawDirectoryName, isDirectory: true),
            projectDirectory.appendingPathComponent(config.exportDirectoryName, isDirectory: true)
        ]
        for root in roots {
            if needsVertical {
                try fileManager.createDirectory(
                    at: root.appendingPathComponent(config.verticalDirectoryName, isDirectory: true),
                    withIntermediateDirectories: true
                )
            }
            if needsHorizontal {
                try fileManager.createDirectory(
                    at: root.appendingPathComponent(config.horizontalDirectoryName, isDirectory: true),
                    withIntermediateDirectories: true
                )
            }
        }
    }

    private static func isDirectory(_ url: URL, fileManager: FileManager) -> Bool {
        var isDir: ObjCBool = false
        return fileManager.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    /// Which orientation subfolders exist under the raw and export folders.
    private struct OrientationFolders {
        let rawVertical: Bool
        let rawHorizontal: Bool
        let exportVertical: Bool
        let exportHorizontal: Bool

        init(raw: URL, export: URL, config: DroneFinalizeConfig, exists: (URL) -> Bool) {
            func sub(_ root: URL, _ name: String) -> Bool {
                exists(root.appendingPathComponent(name, isDirectory: true))
            }
            rawVertical = sub(raw, config.verticalDirectoryName)
            rawHorizontal = sub(raw, config.horizontalDirectoryName)
            exportVertical = sub(export, config.verticalDirectoryName)
            exportHorizontal = sub(export, config.horizontalDirectoryName)
        }

        var isUsed: Bool { rawVertical || rawHorizontal || exportVertical || exportHorizontal }
    }

    private static func orientationMismatches(_ found: OrientationFolders, config: DroneFinalizeConfig) -> [String] {
        let raw = config.rawDirectoryName
        let export = config.exportDirectoryName
        let vertical = config.verticalDirectoryName
        let horizontal = config.horizontalDirectoryName
        func missing(_ present: String, _ absent: String, _ sub: String) -> String {
            "“\(present)/\(sub)/” exists but “\(absent)/\(sub)/” is missing."
        }
        var messages: [String] = []
        if found.rawVertical && !found.exportVertical { messages.append(missing(raw, export, vertical)) }
        if found.exportVertical && !found.rawVertical { messages.append(missing(export, raw, vertical)) }
        if found.rawHorizontal && !found.exportHorizontal { messages.append(missing(raw, export, horizontal)) }
        if found.exportHorizontal && !found.rawHorizontal { messages.append(missing(export, raw, horizontal)) }
        return messages
    }
}
