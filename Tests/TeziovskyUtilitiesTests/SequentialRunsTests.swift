@testable import TeziovskyUtilities
import XCTest

/// A cancelled run may still be finishing a step it can't interrupt (Organize's current
/// export); the next run must not start until it has.
@MainActor
final class SequentialRunsTests: XCTestCase {
    func testTheNextRunWaitsForACancelledRunToFinish() async throws {
        let runs = SequentialRuns()
        var events: [String] = []

        runs.start {
            events.append("first started")
            await Self.uninterruptibleWait()
            events.append("first finished")
        }
        try await Task.sleep(for: .milliseconds(20))
        runs.cancel()
        runs.start { events.append("second started") }
        try await waitUntilIdle(runs)

        XCTAssertEqual(events, ["first started", "first finished", "second started"])
    }

    func testIsStoppingUntilTheCancelledRunReturns() async throws {
        let runs = SequentialRuns()
        runs.start { await Self.uninterruptibleWait() }
        try await Task.sleep(for: .milliseconds(20))

        runs.cancel()
        XCTAssertTrue(runs.isStopping, "The run hasn't returned yet")

        try await waitUntilIdle(runs)
        XCTAssertFalse(runs.isStopping)
    }

    func testCancellingWhenIdleIsNotStopping() async throws {
        let runs = SequentialRuns()
        runs.start {}
        try await waitUntilIdle(runs)

        runs.cancel()

        XCTAssertFalse(runs.isStopping)
    }

    func testCancelReachesTheRunningWork() async throws {
        let runs = SequentialRuns()
        var sawCancellation = false
        runs.start {
            try? await Task.sleep(for: .seconds(5))
            sawCancellation = Task.isCancelled
        }
        try await Task.sleep(for: .milliseconds(20))

        runs.cancel()
        try await waitUntilIdle(runs)

        XCTAssertTrue(sawCancellation)
    }

    /// Like a file write: cancellation doesn't cut it short.
    private static func uninterruptibleWait() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { continuation.resume() }
        }
    }

    private func waitUntilIdle(_ runs: SequentialRuns, timeout: TimeInterval = 5) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while runs.isActive {
            guard Date() < deadline else { return XCTFail("The runs did not finish within \(timeout) s") }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
