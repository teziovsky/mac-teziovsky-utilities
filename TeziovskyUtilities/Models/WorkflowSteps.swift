import Foundation

/// The numbered steps the sidebar lists under the open workflow.
struct WorkflowSteps: Equatable {
    enum State: Equatable {
        case done
        case current
        case upcoming
    }

    struct Item: Identifiable, Equatable {
        let index: Int
        let title: String
        let state: State

        var id: Int { index }
        var number: Int { index + 1 }
    }

    let titles: [String]
    /// -1 before the first step starts (no folder yet, or scanning); `titles.count` once all are done.
    let current: Int

    var items: [Item] {
        titles.enumerated().map { index, title in
            Item(
                index: index, title: title,
                state: index < current ? .done : index == current ? .current : .upcoming
            )
        }
    }
}

extension WorkflowSteps {
    static func localMedia(step: LocalPhotosWorkflowStep, isReviewing: Bool) -> WorkflowSteps {
        WorkflowSteps(
            titles: LocalPhotosWorkflowStep.allCases.map(\.title),
            current: isReviewing ? step.rawValue : -1
        )
    }

    static func externalDrive(_ step: ExternalDriveStep) -> WorkflowSteps {
        let current = switch step {
        case .review: 0
        case .moving: 1
        case .summary: 2
        }
        return WorkflowSteps(titles: ["Review", "Move", "Summary"], current: current)
    }

    /// The finalize phase is three steps of its own, so the list has eight in all.
    static func drone(
        hasProject: Bool, phase: DroneWorkflowPhase, finalizeStep: DroneFinalizeStep
    ) -> WorkflowSteps {
        let titles = [
            "Check layout", "Edit in Resolve", "Scan exports", "Pick a preset", "Compress",
            "Merge dates", "Clean up", "Flatten folders"
        ]
        guard hasProject else { return WorkflowSteps(titles: titles, current: -1) }
        let current = switch phase {
        case .done: titles.count
        case .finalize: phase.rawValue + finalizeStep.rawValue
        default: phase.rawValue
        }
        return WorkflowSteps(titles: titles, current: current)
    }
}
