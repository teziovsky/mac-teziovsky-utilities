import Foundation

/// The words and small decisions behind the Organize Drone Footage screens. Pure, so they are tested.
enum DroneText {
    enum CompressionState: Equatable {
        case waiting
        case running(fraction: Double, text: String)
        case done
        case failed(String)
    }

    /// One state per export, in queue order.
    static func compressionStates(
        exports: [DroneUncompressedExport], progress: HandBrakeCompressionProgress?, failures: [OrganizeFailure]
    ) -> [CompressionState] {
        exports.enumerated().map { index, export in
            if let failure = failures.first(where: { $0.filename == export.relativePath }) {
                return .failed(failure.message)
            }
            guard let progress else { return .waiting }
            if index < progress.completed { return .done }
            guard !progress.isComplete, index == progress.current - 1 else { return .waiting }
            let percent = "\(Int((progress.fileFraction * 100).rounded(.down)))%"
            let text = [percent, progress.eta.flatMap(remaining)].compactMap { $0 }.joined(separator: ", ")
            return .running(fraction: progress.fileFraction, text: text)
        }
    }

    /// HandBrake's "00h02m10s" as "2 min left"; nil when it doesn't parse.
    static func remaining(_ eta: String) -> String? {
        guard let match = eta.wholeMatch(of: /(\d+)h(\d+)m(\d+)s/),
              let hours = Int(match.1), let minutes = Int(match.2) else { return nil }
        if hours > 0 { return "\(hours) h \(minutes) min left" }
        return minutes > 0 ? "\(minutes) min left" : "less than a minute left"
    }

    static func sizeReduction(original: Int64?, compressed: Int64?) -> String? {
        guard let original, let compressed, original > 0, compressed < original else { return nil }
        let percent = Int((Double(original - compressed) / Double(original) * 100).rounded())
        return percent > 0 ? "\(percent)% smaller" : nil
    }

    /// "horizontal/Zakopane.mp4" → the name and, when it isn't at the top level, its folder.
    static func split(_ relativePath: String) -> (name: String, folder: String?) {
        let path = relativePath as NSString
        let folder = path.deletingLastPathComponent
        return (path.lastPathComponent, folder.isEmpty || folder == "." ? nil : folder)
    }

    static func flattenSubtitle(_ config: DroneFinalizeConfig) -> String {
        let raw = config.rawDirectoryName
        return "Finished files move into the project folder, then “\(config.exportDirectoryName)” is removed. "
            + (config.keepRawAfterFinalize ? "“\(raw)” is kept." : "“\(raw)” goes to the Trash.")
    }

    static func doneSubtitle(_ config: DroneFinalizeConfig) -> String {
        config.preserveOrientationOnFlatten
            ? "They are in the project folder, with the orientation subfolders kept."
            : "They are in the project folder."
    }
}
