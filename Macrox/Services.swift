import Foundation
import HealthKit
import SwiftData

// MARK: - Apple Health

@MainActor
final class HealthService {
    static let shared = HealthService()
    private let store = HKHealthStore()

    var available: Bool { HKHealthStore.isHealthDataAvailable() }

    private let foodTypes: [(HKQuantityTypeIdentifier, String, HKUnit, KeyPath<Macros, Double>)] = [
        (.dietaryEnergyConsumed, "kcal", .kilocalorie(), \.kcal),
        (.dietaryProtein, "p", .gram(), \.p),
        (.dietaryCarbohydrates, "c", .gram(), \.c),
        (.dietaryFatTotal, "f", .gram(), \.f),
    ]

    func requestAuth() async throws {
        var share = Set(foodTypes.map { HKQuantityType($0.0) as HKSampleType })
        share.insert(HKQuantityType(.bodyMass))
        share.insert(HKQuantityType(.bodyFatPercentage))
        let read: Set<HKObjectType> = [HKQuantityType(.bodyMass), HKQuantityType(.bodyFatPercentage)]
        try await store.requestAuthorization(toShare: share, read: read)
    }

    private func meta(_ syncID: String, extra: [String: Any] = [:]) -> [String: Any] {
        var m = extra
        m[HKMetadataKeySyncIdentifier] = syncID
        m[HKMetadataKeySyncVersion] = NSNumber(value: Int64(Date().timeIntervalSince1970 * 1000))
        return m
    }

    private func save(_ objs: [HKObject]) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            store.save(objs) { _, _ in c.resume() }
        }
    }

    private func delete(_ type: HKObjectType, syncID: String) async {
        let pred = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [syncID])
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            store.deleteObjects(of: type, predicate: pred) { _, _, _ in c.resume() }
        }
    }

    /// Saving again with the same sync identifier replaces the earlier sample, so edits just re-save.
    func saveFood(id: UUID, date: Date, name: String, m: Macros) async {
        let samples: [HKObject] = foodTypes.map { t in
            HKQuantitySample(type: HKQuantityType(t.0), quantity: HKQuantity(unit: t.2, doubleValue: max(0, m[keyPath: t.3])),
                             start: date, end: date,
                             metadata: meta("\(id.uuidString)-\(t.1)", extra: [HKMetadataKeyFoodType: name]))
        }
        await save(samples)
    }

    func deleteFood(id: UUID) async {
        for t in foodTypes { await delete(HKQuantityType(t.0), syncID: "\(id.uuidString)-\(t.1)") }
    }

    func saveWeight(day: String, date: Date, kg: Double, bodyFat: Double?) async {
        var objs: [HKObject] = [
            HKQuantitySample(type: HKQuantityType(.bodyMass), quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg),
                             start: date, end: date, metadata: meta("peso-\(day)"))
        ]
        if let bf = bodyFat {
            objs.append(HKQuantitySample(type: HKQuantityType(.bodyFatPercentage), quantity: HKQuantity(unit: .percent(), doubleValue: bf / 100),
                                         start: date, end: date, metadata: meta("grasa-\(day)")))
        } else {
            await delete(HKQuantityType(.bodyFatPercentage), syncID: "grasa-\(day)")
        }
        await save(objs)
    }

    func deleteWeight(day: String) async {
        await delete(HKQuantityType(.bodyMass), syncID: "peso-\(day)")
        await delete(HKQuantityType(.bodyFatPercentage), syncID: "grasa-\(day)")
    }

    /// Weights and body fat recorded by other apps (scales, etc.), latest per day.
    func importWeights(days: Int) async throws -> [String: (kg: Double?, bf: Double?)] {
        let start = Calendar.current.date(byAdding: .day, value: -days, to: .now)!
        let own = Bundle.main.bundleIdentifier
        func fetch(_ id: HKQuantityTypeIdentifier, unit: HKUnit, factor: Double) async throws -> [String: Double] {
            let d = HKSampleQueryDescriptor(
                predicates: [.quantitySample(type: HKQuantityType(id), predicate: HKQuery.predicateForSamples(withStart: start, end: nil))],
                sortDescriptors: [SortDescriptor(\.startDate, order: .forward)])
            var out: [String: Double] = [:]
            for s in try await d.result(for: store) where s.sourceRevision.source.bundleIdentifier != own {
                out[Day.key(s.startDate)] = s.quantity.doubleValue(for: unit) * factor
            }
            return out
        }
        let kg = try await fetch(.bodyMass, unit: .gramUnit(with: .kilo), factor: 1)
        let bf = try await fetch(.bodyFatPercentage, unit: .percent(), factor: 100)
        var out: [String: (kg: Double?, bf: Double?)] = [:]
        for d in Set(kg.keys).union(bf.keys) { out[d] = (kg[d], bf[d]) }
        return out
    }
}

// MARK: - Barcode lookup (Open Food Facts, free)

struct ProductInfo {
    var name: String
    var brand: String
    var per100: Macros
    var servingGrams: Double?
}

enum FoodLookup {
    static func lookup(_ code: String) async throws -> ProductInfo? {
        let fields = "product_name,product_name_es,brands,nutriments,serving_quantity"
        guard let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json?fields=\(fields)") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue("ContadorCalorias/1.0 (iOS; uso personal)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              (obj["status"] as? NSNumber)?.intValue == 1,
              let p = obj["product"] as? [String: Any] else { return nil }

        func num(_ v: Any?) -> Double? {
            if let n = v as? NSNumber { return n.doubleValue }
            if let s = v as? String { return Double(s.replacingOccurrences(of: ",", with: ".")) }
            return nil
        }
        let n = p["nutriments"] as? [String: Any] ?? [:]
        guard let kcal = num(n["energy-kcal_100g"]) ?? num(n["energy_100g"]).map({ $0 / 4.184 }) else { return nil }
        let name = [p["product_name_es"] as? String, p["product_name"] as? String]
            .compactMap { $0?.trimmed }.first { !$0.isEmpty } ?? ""
        let brand = (p["brands"] as? String)?.split(separator: ",").first.map { String($0).trimmed } ?? ""
        let serving = num(p["serving_quantity"]).flatMap { $0 > 0 ? $0 : nil }
        return ProductInfo(name: name, brand: brand,
                           per100: Macros(kcal: kcal, p: num(n["proteins_100g"]) ?? 0,
                                          c: num(n["carbohydrates_100g"]) ?? 0, f: num(n["fat_100g"]) ?? 0),
                           servingGrams: serving)
    }
}

// MARK: - Widget

@MainActor
enum WidgetSync {
    /// Recomputes today's totals and hands them to the widget.
    static func update(_ ctx: ModelContext, _ s: AppSettings) {
        let d = Day.today
        let items = (try? ctx.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.day == d }))) ?? []
        let m = items.reduce(Macros.zero) { $0 + $1.macros }
        let t = s.plan.targets
        SharedStore.save(WidgetSnapshot(day: d, kcal: m.kcal, p: m.p, c: m.c, f: m.f,
                                        tKcal: t.kcal, tP: t.p, tC: t.c, tF: t.f))
    }

    /// Only the targets changed (no data access needed).
    static func updateTargets(_ t: Macros) {
        var s = (SharedStore.load() ?? WidgetSnapshot(day: Day.today)).on(Day.today)
        guard s.tKcal != t.kcal || s.tP != t.p || s.tC != t.c || s.tF != t.f else { return }
        s.tKcal = t.kcal; s.tP = t.p; s.tC = t.c; s.tF = t.f
        SharedStore.save(s)
    }
}

// MARK: - Data actions (keep Health and the widget in step with the app)

@MainActor
enum Log {
    static func healthDate(day: String, at: Date) -> Date {
        let cal = Calendar.current
        let c = cal.dateComponents([.hour, .minute, .second], from: at)
        let d = cal.date(bySettingHour: c.hour ?? 12, minute: c.minute ?? 0, second: c.second ?? 0, of: Day.date(day)) ?? at
        return min(d, .now)
    }

    @discardableResult
    static func add(_ ctx: ModelContext, _ s: AppSettings, day: String, meal: Meal, name: String,
                    grams: Double?, servings: Double = 1, m: Macros, source: String) -> FoodEntry {
        var m = m
        m.kcal = m.kcal.rounded()
        let e = FoodEntry(day: day, meal: meal, name: name.trimmed.isEmpty ? "Alimento" : name.trimmed,
                          grams: grams, servings: servings, m: m, source: source)
        ctx.insert(e)
        try? ctx.save()
        sync(e, s)
        WidgetSync.update(ctx, s)
        return e
    }

    static func sync(_ e: FoodEntry, _ s: AppSettings) {
        guard s.plan.healthSync else { return }
        let id = e.id, date = healthDate(day: e.day, at: e.createdAt), name = e.name, m = e.macros
        Task { await HealthService.shared.saveFood(id: id, date: date, name: name, m: m) }
    }

    static func delete(_ e: FoodEntry, _ ctx: ModelContext, _ s: AppSettings) {
        let id = e.id
        ctx.delete(e)
        try? ctx.save()
        WidgetSync.update(ctx, s)
        if s.plan.healthSync { Task { await HealthService.shared.deleteFood(id: id) } }
    }

    static func copy(_ e: FoodEntry, to day: String, _ ctx: ModelContext, _ s: AppSettings) {
        add(ctx, s, day: day, meal: e.meal, name: e.name, grams: e.grams, servings: e.servings, m: e.macros, source: "copia")
    }

    static func saveWeight(_ ctx: ModelContext, _ s: AppSettings, day: String, kg: Double, bodyFat: Double?, toHealth: Bool = true) {
        let d = day
        if let w = try? ctx.fetch(FetchDescriptor<WeightEntry>(predicate: #Predicate { $0.day == d })).first {
            w.kg = kg
            w.bodyFat = bodyFat
            w.updatedAt = .now
        } else {
            ctx.insert(WeightEntry(day: day, kg: kg, bodyFat: bodyFat))
        }
        try? ctx.save()
        if toHealth && s.plan.healthSync {
            let date = day == Day.today ? Date.now : healthDate(day: day, at: Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: .now)!)
            Task { await HealthService.shared.saveWeight(day: d, date: date, kg: kg, bodyFat: bodyFat) }
        }
    }

    static func deleteWeight(_ w: WeightEntry, _ ctx: ModelContext, _ s: AppSettings) {
        let d = w.day
        ctx.delete(w)
        try? ctx.save()
        if s.plan.healthSync { Task { await HealthService.shared.deleteWeight(day: d) } }
    }

    /// Creates or updates the saved food behind a template and marks it as used.
    static func upsertSaved(_ ctx: ModelContext, _ t: FoodTemplate) {
        let all = (try? ctx.fetch(FetchDescriptor<SavedFood>())) ?? []
        let existing = all.first { $0.id == t.savedID }
            ?? all.first { t.barcode != nil && $0.barcode == t.barcode }
            ?? all.first { !$0.isMeal && !t.isMeal && $0.name.lowercased() == t.name.trimmed.lowercased() }
        let f = existing ?? SavedFood(name: t.name.trimmed)
        if existing == nil { ctx.insert(f) }
        f.name = t.name.trimmed.isEmpty ? f.name : t.name.trimmed
        f.brand = t.brand
        if t.barcode != nil { f.barcode = t.barcode }
        if !t.isMeal {
            f.baseGrams = t.baseGrams
            f.base = t.base
            f.servingGrams = t.servingGrams
        }
        f.lastQty = t.qty
        f.uses += 1
        f.lastUsed = .now
        try? ctx.save()
    }
}
