import Foundation

/// Runs long operations one after another. Cancelling only asks a run to stop: it may still be
/// finishing a step it can't interrupt (Organize's current export), so the next run waits until
/// it has returned and two runs never overlap.
@MainActor
@Observable
final class SequentialRuns {
    /// A cancelled run hasn't returned yet.
    private(set) var isStopping = false
    /// Some run, cancelled or not, hasn't returned yet.
    private(set) var isActive = false

    @ObservationIgnored private var current: Task<Void, Never>?
    @ObservationIgnored private var latest: UUID?

    func start(_ work: @escaping @MainActor () async -> Void) {
        let previous = current
        let token = UUID()
        latest = token
        isActive = true
        current = Task {
            await previous?.value
            if self.latest == token { self.isStopping = false }
            await work()
            if self.latest == token {
                self.isActive = false
                self.isStopping = false
            }
        }
    }

    /// Cancels the latest run. `isStopping` stays true until it has returned.
    func cancel() {
        guard isActive, let current else { return }
        current.cancel()
        isStopping = true
    }
}
