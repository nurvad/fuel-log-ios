import Foundation

/// Общие константы и модель снимка между приложением и расширением виджета.
enum WidgetShared {

    /// Должен совпадать с App Group в entitlements обоих таргетов
    /// (group.ru.multitool.fuellog.ios нужно зарегистрировать в Apple Developer).
    static let appGroup = "group.ru.multitool.fuellog.ios"
    static let stateKey = "fl.widget.state"

    static func saveState(_ json: String) {
        UserDefaults.standard.set(json, forKey: stateKey)
        UserDefaults(suiteName: appGroup)?.set(json, forKey: stateKey)
    }

    static func loadStateJSON() -> String? {
        if let shared = UserDefaults(suiteName: appGroup)?.string(forKey: stateKey), !shared.isEmpty {
            return shared
        }
        if let own = UserDefaults.standard.string(forKey: stateKey), !own.isEmpty {
            return own
        }
        return nil
    }
}

struct WidgetFuelInfo: Codable {
    var label: String?
    var color: String?
    var avgText: String?
    var unitText: String?
    var deltaText: String?
    var deltaDir: Int?
    var pct: Int?
    var tankText: String?
    var rangeText: String?
    var gaugeValue: Double?
    var gaugeMax: Double?
}

struct WidgetFuelSecond: Codable {
    var label: String?
    var color: String?
    var avgText: String?
    var unitText: String?
    var pct: Int?
    var tankText: String?
    var rangeText: String?
}

struct WidgetSnapshot: Codable {
    var v: Int?
    var hasData: Bool?
    var primary: WidgetFuelInfo?
    var second: WidgetFuelSecond?
    var trend: [Double]?
}

extension WidgetSnapshot {

    static func decode(_ json: String?) -> WidgetSnapshot? {
        guard let json = json, let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static var placeholder: WidgetSnapshot {
        WidgetSnapshot(
            v: 1,
            hasData: true,
            primary: WidgetFuelInfo(
                label: "АИ-95",
                color: "#2ecc71",
                avgText: "7,85",
                unitText: "л/100",
                deltaText: "▼ 0,12",
                deltaDir: -1,
                pct: 62,
                tankText: "Бак 62%",
                rangeText: "~410 км",
                gaugeValue: 7.85,
                gaugeMax: 10
            ),
            second: nil,
            trend: [7.4, 7.9, 7.1, 8.2, 7.6, 7.8]
        )
    }
}
