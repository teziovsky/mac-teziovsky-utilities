import Foundation
import UserNotifications

/// Posts a local notification. A no-op outside an app bundle (no bundle identifier, or `swift test`),
/// where `UNUserNotificationCenter` would crash.
@MainActor
enum ExternalDriveNotifier {
    private static var didRequestAuthorization = false

    /// True only inside a real `.app`: `swift test` runs inside xctest, which has a bundle identifier but no
    /// app bundle, and the notification center throws there too.
    private static var canNotify: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundleURL.pathExtension == "app"
    }

    /// Asks once per launch, when the first run starts, so the prompt appears while the owner is there.
    static func requestAuthorization() {
        guard canNotify else { return }
        Task { _ = await authorizeOnce() }
    }

    static func post(title: String, body: String) {
        guard canNotify else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        Task {
            guard await authorizeOnce() else { return }
            try? await UNUserNotificationCenter.current().add(request)
        }
    }

    /// Asks the first time only. Later calls just try to post: the owner may have allowed
    /// notifications in System Settings since.
    private static func authorizeOnce() async -> Bool {
        guard !didRequestAuthorization else { return true }
        didRequestAuthorization = true
        let granted = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        return granted ?? false
    }
}
