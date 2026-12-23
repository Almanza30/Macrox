import Foundation
import Observation

enum Sex: String, Codable, CaseIterable, Identifiable {
    case hombre, mujer
    var id: String { rawValue }
    var title: String { self == .hombre ? "Hombre" : "Mujer" }
}

enum GoalType: String, Codable, CaseIterable, Identifiable {
    case deficit, mantenimiento, volumen
    var id: String { rawValue }
    var title: String {
        switch self {
        case .deficit: "Déficit"
        case .mantenimiento: "Mantener"
        case .volumen: "Volumen"
        }
    }
    var rates: [Double] {
        switch self {
        case .deficit: [0.25, 0.5, 0.75, 1.0]
        case .mantenimiento: [0]
        case .volumen: [0.1, 0.25, 0.5]
        }
    }
    var defaultRate: Double { self == .deficit ? 0.5 : self == .volumen ? 0.25 : 0 }
}

struct PlanSettings: Codable, Equatable {
    // Profile (for the starting estimate of maintenance calories)
    var sex: Sex = .hombre
    var age: Int = 30
    var heightCm: Double = 170
    var activity: Double = 1.375
    /// Optional manual starting maintenance; overrides the formula.
    var initialTDEE: Double?

    // Goal
    var goalType: GoalType = .mantenimiento
    var rate: Double = 0
    var goalWeight: Double?
    var startWeight: Double?
    var startDay: String?

    // Macro preferences
    var proteinPerKg: Double = 2.0
    var fatPercent: Double = 27

    // Current daily targets
    var targets = Macros(kcal: 2200, p: 150, c: 230, f: 70)
    var lastCheckIn: String?
    /// Calendar weekday: 1 = domingo, 2 = lunes … 7 = sábado
    var checkInWeekday: Int = 2
    var configured = false

    var healthSync = false

    /// kg per week, negative when losing.
    var signedRate: Double {
        switch goalType {
        case .deficit: -abs(rate)
        case .volumen: abs(rate)
        case .mantenimiento: 0
        }
    }
}

@Observable
final class AppSettings {
    var plan: PlanSettings {
        didSet {
            save()
            if plan.targets != oldValue.targets {
                let t = plan.targets
                Task { @MainActor in WidgetSync.updateTargets(t) }
            }
        }
    }

    init() {
        if let d = UserDefaults.standard.data(forKey: "plan"),
           let p = try? JSONDecoder().decode(PlanSettings.self, from: d) {
            plan = p
        } else {
            plan = PlanSettings()
        }
    }

    private func save() {
        if let d = try? JSONEncoder().encode(plan) {
            UserDefaults.standard.set(d, forKey: "plan")
        }
    }
}

// MARK: - Calculations

struct TrendPoint: Identifiable {
    var day: String
    var kg: Double
    var id: String { day }
}

struct TDEEResult {
    var tdee: Double
    var prior: Double
    var dataTDEE: Double?
    /// 0…1: how much of the estimate comes from your own data instead of the formula.
    var confidence: Double
    var loggedDays: Int
    var weighIns: Int
    var avgIntake: Double?
    /// kg per week from the weight regression.
    var weeklyChange: Double?
}

enum Engine {
    static let kcalPerKg = 7700.0

    static func mifflin(_ p: PlanSettings, weight: Double) -> Double {
        10 * weight + 6.25 * p.heightCm - 5 * Double(p.age) + (p.sex == .hombre ? 5 : -161)
    }

    static func prior(_ p: PlanSettings, weight: Double?) -> Double {
        if let t = p.initialTDEE, t > 0 { return t }
        return (mifflin(p, weight: weight ?? 70) * p.activity / 10).rounded() * 10
    }

    /// Average of the weigh-ins in the 7 days ending on `day` (inclusive).
    static func weeklyAverage(_ ws: [WeightEntry], endingAt day: String = Day.today) -> (kg: Double?, bf: Double?) {
        let from = Day.add(day, -6)
        let w = ws.filter { $0.day >= from && $0.day <= day }
        guard !w.isEmpty else { return (nil, nil) }
        let kg = w.map(\.kg).reduce(0, +) / Double(w.count)
        let bfs = w.compactMap(\.bodyFat)
        return (kg, bfs.isEmpty ? nil : bfs.reduce(0, +) / Double(bfs.count))
    }

    /// Weekly average, or the latest weigh-in if there is none this week.
    static func currentWeight(_ ws: [WeightEntry]) -> Double? {
        weeklyAverage(ws).kg ?? ws.max(by: { $0.day < $1.day })?.kg
    }

    /// 7-day rolling average at each weigh-in.
    static func trend(_ ws: [WeightEntry]) -> [TrendPoint] {
        let s = ws.sorted { $0.day < $1.day }
        return s.map { w in
            let from = Day.add(w.day, -6)
            let win = s.filter { $0.day >= from && $0.day <= w.day }
            return TrendPoint(day: w.day, kg: win.map(\.kg).reduce(0, +) / Double(win.count))
        }
    }

    static func intakeByDay(_ entries: [FoodEntry]) -> [String: Macros] {
        var m: [String: Macros] = [:]
        for e in entries { m[e.day, default: .zero] = m[e.day, default: .zero] + e.macros }
        return m
    }

    /// Adaptive maintenance estimate (like MacroFactor): compares what you ate with how your
    /// weight changed over the last 4 weeks, blended with the formula while data is scarce.
    static func estimate(intake: [String: Macros], weights: [WeightEntry], plan: PlanSettings,
                         today: String = Day.today) -> TDEEResult {
        let from = Day.add(today, -28), yest = Day.add(today, -1)
        let kc = intake.filter { $0.key >= from && $0.key <= yest && $0.value.kcal > 0 }.map(\.value.kcal)
        let ws = weights.filter { $0.day >= from && $0.day <= today }.sorted { $0.day < $1.day }
        let pr = prior(plan, weight: currentWeight(weights))
        var r = TDEEResult(tdee: pr, prior: pr, dataTDEE: nil, confidence: 0, loggedDays: kc.count,
                           weighIns: ws.count, avgIntake: kc.isEmpty ? nil : kc.reduce(0, +) / Double(kc.count),
                           weeklyChange: nil)
        guard ws.count >= 3, let first = ws.first, let last = ws.last else { return r }
        let span = Double(Day.diff(first.day, last.day))
        guard span >= 7 else { return r }

        let xs = ws.map { Double(Day.diff(from, $0.day)) }, ys = ws.map(\.kg)
        let n = Double(xs.count)
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        var sxy = 0.0, sxx = 0.0
        for i in xs.indices {
            sxy += (xs[i] - mx) * (ys[i] - my)
            sxx += (xs[i] - mx) * (xs[i] - mx)
        }
        guard sxx > 0 else { return r }
        let slope = sxy / sxx
        r.weeklyChange = slope * 7

        guard kc.count >= 7, let avg = r.avgIntake else { return r }
        let data = avg - slope * kcalPerKg
        let conf = min(1, Double(kc.count) / 21) * min(1, span / 21)
        r.dataTDEE = data
        r.confidence = conf
        r.tdee = ((conf * data + (1 - conf) * pr) / 10).rounded() * 10
        return r
    }

    static func targets(tdee: Double, plan: PlanSettings, weight: Double?) -> Macros {
        let kcal = max(1200, ((tdee + plan.signedRate * kcalPerKg / 7) / 10).rounded() * 10)
        let p = (plan.proteinPerKg * (weight ?? 70)).rounded()
        let f = (kcal * plan.fatPercent / 100 / 9).rounded()
        let c = max(0, ((kcal - 4 * p - 9 * f) / 4).rounded())
        return Macros(kcal: kcal, p: p, c: c, f: f)
    }

    /// The most recent check-in day on or before today.
    static func lastCheckInDay(_ plan: PlanSettings, today: String = Day.today) -> String {
        var d = today
        for _ in 0..<7 {
            if Calendar.current.component(.weekday, from: Day.date(d)) == plan.checkInWeekday { return d }
            d = Day.add(d, -1)
        }
        return today
    }

    static func checkInDue(_ plan: PlanSettings) -> Bool {
        plan.configured && (plan.lastCheckIn ?? "") < lastCheckInDay(plan)
    }

    /// Fraction of the way from the start weight to the goal, using the weekly average.
    static func progress(_ plan: PlanSettings, current: Double?) -> Double? {
        guard let g = plan.goalWeight, let s = plan.startWeight, let c = current, abs(g - s) > 0.05 else { return nil }
        return min(1, max(0, (c - s) / (g - s)))
    }

    static let weekdays = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]
}
