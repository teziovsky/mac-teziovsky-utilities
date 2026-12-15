import Foundation

/// Top-level phases of the guided drone workflow.
enum DroneWorkflowPhase: Int, CaseIterable, Sendable {
    case validateLayout = 0
    case waitForResolve
    case scanExport
    case pickPreset
    case compress
    case finalize
    case done
}

/// The ordered steps of the drone finalize sub-wizard.
enum DroneFinalizeStep: Int, CaseIterable, Sendable {
    case merge = 0
    case cleanup
    case flatten
    case done

    /// The step's name in the sidebar, for messages.
    var title: String {
        switch self {
        case .merge: "Merge dates"
        case .cleanup: "Clean up"
        case .flatten: "Flatten folders"
        case .done: "Done"
        }
    }
}

/// A read-only snapshot of a file's metadata for display in the merge step.
struct MediaMetadataSnapshot: Sendable, Equatable {
    var fileName: String
    var fileSizeBytes: Int64?
    var creationDate: Date?
    var modificationDate: Date?
    var containerCreationDate: Date?
    var dimensions: String?
    var duration: String?
}

/// A matched original/compressed pair plus its loaded metadata (for the merge step UI).
struct DronePairMetadata: Identifiable, Sendable {
    let id: String
    let sourceName: String
    let compressedName: String
    let finalName: String
    let isVideo: Bool
    var original: MediaMetadataSnapshot?
    var compressed: MediaMetadataSnapshot?
}
