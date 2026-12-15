import Foundation
@testable import TeziovskyUtilities
import XCTest

/// The sidebar's step list: one list per workflow, whatever the service calls its stages.
@MainActor
final class WorkflowStepsTests: XCTestCase {
    func testMarksStepsBeforeTheCurrentOneAsDone() {
        let steps = WorkflowSteps(titles: ["A", "B", "C"], current: 1)
        XCTAssertEqual(steps.items.map(\.state), [.done, .current, .upcoming])
        XCTAssertEqual(steps.items.map(\.number), [1, 2, 3])
    }

    func testNothingIsCurrentBeforeTheFirstStepOrAfterTheLast() {
        XCTAssertEqual(WorkflowSteps(titles: ["A", "B"], current: -1).items.map(\.state), [.upcoming, .upcoming])
        XCTAssertEqual(WorkflowSteps(titles: ["A", "B"], current: 2).items.map(\.state), [.done, .done])
    }

    func testLocalMediaHasFourStepsAndStartsBeforeTheFirst() {
        let steps = WorkflowSteps.localMedia(step: .convert, isReviewing: false)
        XCTAssertEqual(steps.items.map(\.title), ["Convert media", "Repair dates", "Organize files", "Summary"])
        XCTAssertEqual(steps.current, -1)
        XCTAssertEqual(WorkflowSteps.localMedia(step: .complete, isReviewing: true).current, 3)
    }

    func testExternalDriveHasThreeSteps() {
        XCTAssertEqual(WorkflowSteps.externalDrive(.review).items.map(\.title), ["Review", "Move", "Summary"])
        XCTAssertEqual(WorkflowSteps.externalDrive(.review).current, 0)
        XCTAssertEqual(WorkflowSteps.externalDrive(.summary).current, 2)
    }

    func testDroneMergesThePhaseAndTheFinalizeStepIntoEightSteps() {
        let index = { (phase: DroneWorkflowPhase, step: DroneFinalizeStep) in
            WorkflowSteps.drone(hasProject: true, phase: phase, finalizeStep: step).current
        }
        XCTAssertEqual(WorkflowSteps.drone(hasProject: false, phase: .validateLayout, finalizeStep: .merge).current, -1)
        XCTAssertEqual(index(.validateLayout, .merge), 0)
        XCTAssertEqual(index(.compress, .merge), 4)
        XCTAssertEqual(index(.finalize, .merge), 5)
        XCTAssertEqual(index(.finalize, .cleanup), 6)
        XCTAssertEqual(index(.finalize, .flatten), 7)
        XCTAssertEqual(index(.done, .done), 8)
        XCTAssertEqual(WorkflowSteps.drone(hasProject: true, phase: .done, finalizeStep: .done).items.count, 8)
    }
}

@MainActor
final class SidebarNavigationTests: XCTestCase {
    func testTheSidebarOpensEveryWorkflowFromEveryOther() {
        let state = makeState()
        for target in AppRoute.sidebar {
            state.route = .localPhotos
            XCTAssertEqual(state.decision(for: .openWorkflow(target)), .perform, "\(target)")
        }
        state.route = .home
        state.run(.openWorkflow(.drone))
        XCTAssertEqual(state.route, .drone)
        state.run(.openWorkflow(.home))
        XCTAssertEqual(state.route, .home)
    }

    func testSwitchingWorkflowsIsBlockedWhileWorkRuns() {
        let state = makeState()
        state.route = .externalDrive
        state.externalDriveService.setRunningForTesting(transferring: true)
        assertNotice(state.decision(for: .openWorkflow(.home)), contains: "Use Cancel")
        assertNotice(state.decision(for: .openWorkflow(.drone)), contains: "Use Cancel")
        XCTAssertEqual(state.decision(for: .openWorkflow(.externalDrive)), .perform, "Already there: nothing to block")
        state.run(.openWorkflow(.drone))
        XCTAssertEqual(state.route, .externalDrive)
    }

    func testOpeningPhotosAgainClosesTheAlbum() async throws {
        let state = makeState()
        state.route = .photos
        state.selectedAlbum = PhotoAlbum(
            id: "a", name: "a", mediaCount: 1, photoCount: 1, videoCount: 0, collectionIdentifier: "a"
        )
        state.run(.openWorkflow(.photos))
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertNil(state.selectedAlbum)
        XCTAssertEqual(state.route, .photos)
    }

    func testTheSidebarTogglesInEveryWorkflow() {
        let state = makeState()
        for route in AppRoute.sidebar {
            state.route = route
            XCTAssertEqual(state.decision(for: .toggleSidebar), .perform, "\(route)")
        }
    }

    func testLocalStepsNeedAFolder() {
        let state = makeState()
        state.route = .localPhotos
        assertNotice(state.decision(for: .openStep(1)), contains: "⌘O")
    }

    func testDroneStepsOnlyGoBack() throws {
        let project = FileManager.default.temporaryDirectory
            .appendingPathComponent("Steps-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: project) }
        for name in ["raw", "export"] {
            try FileManager.default.createDirectory(
                at: project.appendingPathComponent(name), withIntermediateDirectories: true
            )
        }
        let state = makeState()
        state.route = .drone
        assertNotice(state.decision(for: .openStep(0)), contains: "⌘O")
        state.droneWorkflow.loadProject(projectDirectory: project, config: .default)
        state.droneWorkflow.continueFromValidation()
        state.droneWorkflow.finishResolveEditing()
        XCTAssertEqual(state.workflowSteps?.current, 2)
        assertNotice(state.decision(for: .openStep(4)), contains: "Finish this step first")
        state.run(.openStep(0))
        XCTAssertEqual(state.workflowSteps?.current, 0)
    }

    func testStepsExplainThemselvesWhereThereAreNone() {
        let state = makeState()
        state.route = .home
        XCTAssertNil(state.workflowSteps)
        assertNotice(state.decision(for: .openStep(0)), contains: "no steps")
    }

    private func makeState() -> AppState {
        let state = AppState()
        state.playsAlertSound = false
        state.isPresentingModalUI = { false }
        return state
    }

    private func assertNotice(
        _ decision: CommandDecision, contains fragment: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        guard case .notice(let message) = decision else {
            return XCTFail("Expected a notice containing “\(fragment)”, got \(decision)", file: file, line: line)
        }
        XCTAssertTrue(message.contains(fragment), "“\(message)” lacks “\(fragment)”", file: file, line: line)
    }
}
