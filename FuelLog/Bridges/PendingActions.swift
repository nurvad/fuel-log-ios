import Foundation

extension Notification.Name {
    static let pendingActionsChanged = Notification.Name("ru.multitool.fuellog.pendingActionsChanged")
}

/// Одноразовые действия из уведомлений и виджетов, ожидающие загрузки веб-слоя.
final class PendingActions {

    static let shared = PendingActions()

    private var notifyAction = ""
    private var widgetAction = ""

    private init() {}

    func setNotifyAction(_ action: String) {
        guard !action.isEmpty else { return }
        notifyAction = action
        NotificationCenter.default.post(name: .pendingActionsChanged, object: nil)
    }

    func setWidgetAction(_ action: String) {
        guard !action.isEmpty else { return }
        widgetAction = action
        NotificationCenter.default.post(name: .pendingActionsChanged, object: nil)
    }

    func deliver(via js: JSBridge) {
        if !notifyAction.isEmpty {
            let action = notifyAction
            notifyAction = ""
            let literal = JSBridge.jsString(action)
            js.eval("try{window.__flIosSetNotifyAction&&window.__flIosSetNotifyAction(\(literal));window.__flNotifyAction&&window.__flNotifyAction();}catch(e){}")
        }
        if !widgetAction.isEmpty {
            let action = widgetAction
            widgetAction = ""
            let literal = JSBridge.jsString(action)
            js.eval("try{window.__flIosSetWidgetAction&&window.__flIosSetWidgetAction(\(literal));window.__flWidgetAction&&window.__flWidgetAction();}catch(e){}")
        }
    }

    /// Разбор deep link из виджета: fuellog://add?fuel=… и fuellog://voice.
    func capture(url: URL) {
        guard url.scheme?.lowercased() == "fuellog" else { return }
        let host = (url.host ?? "").lowercased()
        if host == "voice" {
            setWidgetAction("voice")
            return
        }
        if host == "add" {
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            var fuel = components?.queryItems?.first(where: { $0.name == "fuel" })?.value ?? ""
            fuel = fuel.trimmingCharacters(in: .whitespacesAndNewlines)
            if fuel.count > 20 { fuel = String(fuel.prefix(20)) }
            setWidgetAction("add|" + fuel)
        }
    }
}
