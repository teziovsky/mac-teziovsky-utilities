import Foundation

enum DroneProjectLayoutMode: Equatable, Sendable {
    case flat
    case oriented(vertical: Bool, horizontal: Bool)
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
    let treeLines: [String]

    var canContinue: Bool {
        status == .valid || status == .validWithWarnings
    }
}

enum DroneProjectValidator {
    static func validate(projectDirectory: URL, config: DroneFinalizeConfig) -> DroneProjectValidationResult {
        let fileManager = FileManager.default
        var messages: [String] = []
        var treeLines: [String] = ["\(projectDirectory.lastPathComponent)/"]

        let rawDir = projectDirectory.appendingPathComponent(config.rawDirectoryName, isDirectory: true)
        let exportDir = projectDirectory.appendingPathComponent(config.exportDirectoryName, isDirectory: true)

        guard isDirectory(rawDir, fileManager: fileManager) else {
            return invalid(
                messages: ["Missing required “\(config.rawDirectoryName)/” folder."],
                treeLines: treeLines
            )
        }
        treeLines.append("├── \(config.rawDirectoryName)/")

        guard isDirectory(exportDir, fileManager: fileManager) else {
            return invalid(
                messages: ["Missing required “\(config.exportDirectoryName)/” folder."],
                treeLines: treeLines
            )
        }
        treeLines.append("└── \(config.exportDirectoryName)/")

        let found = OrientationFolders(raw: rawDir, export: exportDir, config: config) {
            isDirectory($0, fileManager: fileManager)
        }
        let layoutMode: DroneProjectLayoutMode = found.isUsed
            ? .oriented(vertical: found.rawVertical || found.exportVertical,
                        horizontal: found.rawHorizontal || found.exportHorizontal)
            : .flat

        if found.isUsed {
            appendOrientationTree(to: &treeLines, found: found, config: config)
            messages += orientationMismatches(found, config: config)
        }

        if messages.isEmpty {
            return DroneProjectValidationResult(
                status: .valid,
                layoutMode: layoutMode,
                messages: ["Project layout looks good."],
                treeLines: treeLines
            )
        }

        return DroneProjectValidationResult(
            status: .validWithWarnings,
            layoutMode: layoutMode,
            messages: messages,
            treeLines: treeLines
        )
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

    private static func invalid(messages: [String], treeLines: [String]) -> DroneProjectValidationResult {
        DroneProjectValidationResult(
            status: .invalid,
            layoutMode: nil,
            messages: messages,
            treeLines: treeLines
        )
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

    private static func appendOrientationTree(
        to treeLines: inout [String],
        found: OrientationFolders,
        config: DroneFinalizeConfig
    ) {
        let vertical = config.verticalDirectoryName
        let horizontal = config.horizontalDirectoryName
        if found.rawVertical {
            treeLines[1] += " (\(vertical)/)"
        }
        if found.exportVertical {
            treeLines[2] += " (\(vertical)/)"
        }
        if found.rawHorizontal {
            treeLines[1] += found.rawVertical ? ", \(horizontal)/" : " (\(horizontal)/)"
        }
        if found.exportHorizontal {
            treeLines[2] += found.exportVertical ? ", \(horizontal)/" : " (\(horizontal)/)"
        }
    }
}
