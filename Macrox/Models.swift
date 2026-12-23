import Foundation
import SwiftData

// MARK: - Basics

enum Meal: String, CaseIterable, Codable, Identifiable {
    case desayuno, comida, cena, snacks
    var id: String { rawValue }
    var title: String {
        switch self {
        case .desayuno: "Desayuno"
        case .comida: "Comida"
        case .cena: "Cena"
        case .snacks: "Snacks"
        }
    }
    static func now() -> Meal {
        let h = Calendar.current.component(.hour, from: .now)
        return h < 11 ? .desayuno : h < 17 ? .comida : h < 22 ? .cena : .snacks
    }
}

struct Macros: Codable, Hashable {
    var kcal: Double = 0
    var p: Double = 0
    var c: Double = 0
    var f: Double = 0

    static let zero = Macros()
    static func + (a: Macros, b: Macros) -> Macros {
        Macros(kcal: a.kcal + b.kcal, p: a.p + b.p, c: a.c + b.c, f: a.f + b.f)
    }
    func scaled(_ k: Double) -> Macros { Macros(kcal: kcal * k, p: p * k, c: c * k, f: f * k) }
    var kcalFromMacros: Double { 4 * p + 4 * c + 9 * f }
}

/// Day keys are "yyyy-MM-dd" strings in the local calendar: easy to compare and query.
enum Day {
    static let fmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static let es = Locale(identifier: "es_MX")

    static func key(_ d: Date) -> String { fmt.string(from: d) }
    static func date(_ k: String) -> Date { fmt.date(from: k) ?? .now }
    static var today: String { key(.now) }
    static func add(_ k: String, _ n: Int) -> String {
        key(Calendar.current.date(byAdding: .day, value: n, to: date(k)) ?? date(k))
    }
    /// Days from a to b (b − a).
    static func diff(_ a: String, _ b: String) -> Int {
        Calendar.current.dateComponents([.day], from: date(a), to: date(b)).day ?? 0
    }
    static func label(_ k: String) -> String {
        if k == today { return "Hoy" }
        if k == add(today, -1) { return "Ayer" }
        return date(k).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(es))
    }
    static func short(_ k: String) -> String {
        date(k).formatted(.dateTime.day().month(.abbreviated).locale(es))
    }
}

extension Double {
    /// Whole number with grouping: 2,150
    var k0: String { Int(self.rounded()).formatted() }
    /// Up to one decimal: 72.4
    var k1: String { formatted(.number.precision(.fractionLength(0...1))) }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: - Stored models

@Model
final class FoodEntry {
    var id: UUID = UUID()
    var day: String = ""
    var mealRaw: String = Meal.comida.rawValue
    var name: String = ""
    /// Grams eaten, when the food is measured in grams. nil = measured in portions.
    var grams: Double?
    var servings: Double = 1
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var createdAt: Date = Date()
    var source: String = ""

    init(day: String, meal: Meal, name: String, grams: Double?, servings: Double, m: Macros, source: String) {
        self.day = day
        self.mealRaw = meal.rawValue
        self.name = name
        self.grams = grams
        self.servings = servings
        self.kcal = m.kcal
        self.protein = m.p
        self.carbs = m.c
        self.fat = m.f
        self.source = source
    }

    var meal: Meal {
        get { Meal(rawValue: mealRaw) ?? .snacks }
        set { mealRaw = newValue.rawValue }
    }
    var macros: Macros {
        get { Macros(kcal: kcal, p: protein, c: carbs, f: fat) }
        set { kcal = newValue.kcal; protein = newValue.p; carbs = newValue.c; fat = newValue.f }
    }
    var detail: String {
        var s = ""
        if let g = grams, g > 0 { s = "\(g.k1) g · " }
        else if servings != 1 { s = "\(servings.k1) porc. · " }
        return s + "P \(protein.k0) · C \(carbs.k0) · G \(fat.k0)"
    }
}

struct MealComponent: Codable, Hashable {
    var name: String
    var grams: Double?
    var servings: Double
    var m: Macros
}

@Model
final class SavedFood {
    var id: UUID = UUID()
    var name: String = ""
    var brand: String = ""
    var barcode: String?
    /// Nutrition is given per this many grams (usually 100). nil = per portion.
    var baseGrams: Double?
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var servingGrams: Double?
    /// Last quantity used (grams or portions).
    var lastQty: Double = 1
    /// For saved meals: the items it contains (JSON of [MealComponent]).
    var componentsData: Data?
    var uses: Int = 0
    var lastUsed: Date = Date()

    init(name: String) { self.name = name }

    var base: Macros {
        get { Macros(kcal: kcal, p: protein, c: carbs, f: fat) }
        set { kcal = newValue.kcal; protein = newValue.p; carbs = newValue.c; fat = newValue.f }
    }
    var components: [MealComponent] {
        get { componentsData.flatMap { try? JSONDecoder().decode([MealComponent].self, from: $0) } ?? [] }
        set { componentsData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
    }
    var isMeal: Bool { componentsData != nil }

    var template: FoodTemplate {
        FoodTemplate(name: name, brand: brand, barcode: barcode, baseGrams: baseGrams, base: base,
                     qty: lastQty > 0 ? lastQty : (baseGrams ?? 1), servingGrams: servingGrams,
                     savedID: id, components: components)
    }
    var subtitle: String {
        if isMeal { return "\(components.count) alimentos · \(kcal.k0) kcal" }
        if let g = baseGrams { return "\(kcal.k0) kcal / \(g.k0) g" }
        return "\(kcal.k0) kcal / porción · P \(protein.k0) · C \(carbs.k0) · G \(fat.k0)"
    }
}

@Model
final class WeightEntry {
    @Attribute(.unique) var day: String = ""
    var kg: Double = 0
    /// Body fat percentage, 0–100.
    var bodyFat: Double?
    var updatedAt: Date = Date()

    init(day: String, kg: Double, bodyFat: Double?) {
        self.day = day
        self.kg = kg
        self.bodyFat = bodyFat
    }
}

// MARK: - Food template (what the portion screen edits)

struct FoodTemplate: Hashable, Identifiable {
    var id = UUID()
    var name: String
    var brand: String = ""
    var barcode: String?
    var baseGrams: Double?
    var base: Macros
    var qty: Double
    var servingGrams: Double?
    var savedID: UUID?
    var components: [MealComponent] = []
    /// e.g. "1 taza", for the portion button.
    var servingLabel: String?

    var isMeal: Bool { !components.isEmpty }
    var usesGrams: Bool { (baseGrams ?? 0) > 0 }
    var scale: Double { usesGrams ? qty / baseGrams! : qty }
    var total: Macros { base.scaled(scale) }
}
