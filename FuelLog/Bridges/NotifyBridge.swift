import Foundation
import UserNotifications

final class NotifyBridge: NSObject, UNUserNotificationCenterDelegate {

    static let shared = NotifyBridge()

    weak var js: JSBridge?

    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard
    private let enabledKey = "fl.notify.enabled"
    private let categoryId = "FL_REMINDER"
    private let doneActionId = "fl.done"
    private let snoozeActionId = "fl.snooze"
    private let identifierPrefix = "fl-"

    private override init() {
        super.init()
    }

    func start() {
        center.delegate = self
        let done = UNNotificationAction(identifier: doneActionId, title: "Выполнено", options: [])
        let snooze = UNNotificationAction(identifier: snoozeActionId, title: "Отложить", options: [])
        let category = UNNotificationCategory(
            identifier: categoryId,
            actions: [done, snooze],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func handle(_ body: [String: Any]) {
        let op = body["op"] as? String ?? ""
        switch op {
        case "setEnabled":
            let enabled = body["enabled"] as? Bool ?? false
            defaults.set(enabled, forKey: enabledKey)
            if !enabled {
                center.removeAllPendingNotificationRequests()
            }
        case "sync":
            let payload = body["payload"] as? String ?? "[]"
            schedule(json: payload)
        case "requestPermission":
            requestPermission()
        default:
            break
        }
    }

    private func requestPermission() {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, _ in
            DispatchQueue.main.async {
                self?.js?.callFunction("__flNotifyPerm", arguments: [granted])
            }
        }
    }

    private func schedule(json: String) {
        center.removeAllPendingNotificationRequests()
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let items = object as? [[String: Any]] else {
            return
        }
        let nowMs = Date().timeIntervalSince1970 * 1000.0
        for (index, item) in items.prefix(60).enumerated() {
            let id = String((item["id"] as? String ?? "").prefix(64))
            let atMs = (item["at"] as? NSNumber)?.doubleValue ?? 0
            guard atMs > 0 else { continue }
            let title = String((item["title"] as? String ?? "Напоминание").prefix(120))
            let text = String((item["text"] as? String ?? "").prefix(300))
            let delay = max(1.0, (atMs - nowMs) / 1000.0)

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = text
            content.sound = .default
            content.categoryIdentifier = categoryId
            content.userInfo = ["reminderId": id]

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            let request = UNNotificationRequest(
                identifier: "\(identifierPrefix)\(id)-\(index)",
                content: content,
                trigger: trigger
            )
            center.add(request, withCompletionHandler: nil)
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let reminderId = userInfo["reminderId"] as? String ?? ""
        switch response.actionIdentifier {
        case doneActionId:
            if !reminderId.isEmpty {
                PendingActions.shared.setNotifyAction("done|" + reminderId)
            }
        case snoozeActionId:
            if !reminderId.isEmpty {
                PendingActions.shared.setNotifyAction("snooze|" + reminderId)
            }
        case UNNotificationDefaultActionIdentifier:
            PendingActions.shared.setNotifyAction("reminders")
        default:
            break
        }
        center.removeDeliveredNotifications(withIdentifiers: [response.notification.request.identifier])
        completionHandler()
    }
}
