import Foundation
import WidgetKit

final class WidgetBridge {

    static let shared = WidgetBridge()

    private let defaults = UserDefaults.standard
    private let stateKey = "fl.widget.state"

    private init() {}

    func handle(_ body: [String: Any]) {
        guard (body["op"] as? String) == "pushState" else { return }
        guard let payload = body["payload"] as? String, !payload.isEmpty else { return }
        guard let data = payload.data(using: .utf8),
              (try? JSONSerialization.jsonObject(with: data)) != nil else {
            return
        }
        defaults.set(payload, forKey: stateKey)
        // На этапе 4 снимок дублируется в App Group для расширения WidgetKit.
        WidgetCenter.shared.reloadAllTimelines()
    }
}
