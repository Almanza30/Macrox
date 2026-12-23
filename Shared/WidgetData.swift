import Foundation
import WidgetKit

/// What the app hands the widget: today's totals and the daily targets.
struct WidgetSnapshot: Codable {
    var day: String
    var kcal = 0.0, p = 0.0, c = 0.0, f = 0.0
    var tKcal = 2200.0, tP = 150.0, tC = 230.0, tF = 70.0

    /// The same snapshot for `day`, with the totals reset if it was saved on an earlier day.
    func on(_ day: String) -> WidgetSnapshot {
        guard self.day != day else { return self }
        var s = self
        s.day = day
        s.kcal = 0; s.p = 0; s.c = 0; s.f = 0
        return s
    }
}

enum SharedStore {
    static let key = "widgetSnapshot"

    /// The App Group shared by the app and the widget. AltStore rewrites group IDs when it re-signs
    /// and records the new ones under ALTAppGroups, so that key is checked first.
    static var groupID: String? {
        if let a = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String], let g = a.first { return g }
        return Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String
    }

    static var defaults: UserDefaults {
        groupID.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    static func load() -> WidgetSnapshot? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) }
    }

    static func save(_ s: WidgetSnapshot) {
        guard let d = try? JSONEncoder().encode(s) else { return }
        defaults.set(d, forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func dayKey(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}
