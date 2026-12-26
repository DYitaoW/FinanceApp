import Foundation
import UserNotifications

/// Lightweight delegate allowing mock local notifications to display banners
/// even while the app stays in the foreground.
final class NotificationBannerDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationBannerDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}

/// Requests permission and schedules real local notifications for testing
/// iOS 27+ Shortcuts `Notification` automations against FinanceApp.
nonisolated enum MockNotificationScheduler {
    static func send(title: String, body: String, delaySeconds: TimeInterval = 3) async -> String {
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            guard granted else {
                return "Notifications denied"
            }

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, delaySeconds), repeats: false)
            let request = UNNotificationRequest(
                identifier: "mock-alert-\(UUID().uuidString)",
                content: content,
                trigger: trigger
            )
            try await center.add(request)
            return "Sending in \(Int(delaySeconds))s"
        } catch {
            return "Failed: \(error.localizedDescription)"
        }
    }
}
