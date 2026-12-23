import SwiftUI
import SwiftData

enum TodaySheet: Identifiable {
    case scan(Meal), quick(Meal), search(Meal), edit(FoodEntry), saveMeal(Meal, [FoodEntry]), checkIn

    var id: String {
        switch self {
        case .scan: "scan"
        case .quick: "quick"
        case .search: "search"
        case .edit(let e): "edit-\(e.id)"
        case .saveMeal(let m, _): "save-\(m.rawValue)"
        case .checkIn: "checkin"
        }
    }
}

struct TodayView: View {
    @State private var day = Day.today
    @State private var sheet: TodaySheet?

    var body: some View {
        NavigationStack {
            DayLogView(day: $day, sheet: $sheet)
                .id(day) // rebuild the query when the day changes
                .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .scan(let meal):
                ScanView(day: day, meal: meal)
            case .quick(let meal):
                NavigationStack { QuickAddView(day: day, meal: meal, onDone: { sheet = nil }) }
            case .search(let meal):
                AddFoodView(day: day, meal: meal)
            case .edit(let e):
                NavigationStack { EntryEditor(entry: e) }
            case .saveMeal(let meal, let items):
                NavigationStack { SaveMealView(meal: meal, items: items) }
            case .checkIn:
                NavigationStack { CheckInView() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            // Jump to the new day if the app was left open overnight.
            if day < Day.today && day == Day.add(Day.today, -1) { day = Day.today }
        }
    }
}

struct DayLogView: View {
    @Binding var day: String
    @Binding var sheet: TodaySheet?
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @Query private var entries: [FoodEntry]

    init(day: Binding<String>, sheet: Binding<TodaySheet?>) {
        _day = day
        _sheet = sheet
        let d = day.wrappedValue
        _entries = Query(filter: #Predicate<FoodEntry> { $0.day == d }, sort: \FoodEntry.createdAt)
    }

    private var defaultMeal: Meal { day == Day.today ? Meal.now() : .comida }

    var body: some View {
        let total = entries.reduce(Macros.zero) { $0 + $1.macros }
        List {
            Section {
                Hero(day: $day, total: total, target: settings.plan.targets)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Theme.band)
            }

            if Engine.checkInDue(settings.plan) {
                Section {
                    Button { sheet = .checkIn } label: {
                        Label("Tu revisión semanal está lista", systemImage: "chart.line.uptrend.xyaxis")
                            .font(.headline)
                    }
                }
            } else if !settings.plan.configured {
                Section {
                    Label("Configura tu objetivo en la pestaña Plan para calcular tus metas.", systemImage: "target")
                        .font(.subheadline)
                }
            }

            Section {
                HStack(spacing: 10) {
                    ActionButton(title: "Escanear", icon: "barcode.viewfinder", primary: true) { sheet = .scan(defaultMeal) }
                    ActionButton(title: "Quick add", icon: "bolt.fill") { sheet = .quick(defaultMeal) }
                    ActionButton(title: "Buscar", icon: "magnifyingglass") { sheet = .search(defaultMeal) }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            ForEach(Meal.allCases) { meal in
                let items = entries.filter { $0.meal == meal }
                let sum = items.reduce(Macros.zero) { $0 + $1.macros }
                Section {
                    ForEach(items) { e in
                        Button { sheet = .edit(e) } label: { EntryRow(entry: e) }
                            .tint(.primary)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { Log.delete(e, ctx, settings) } label: {
                                    Label("Eliminar", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading) {
                                Button { Log.copy(e, to: Day.today, ctx, settings) } label: {
                                    Label("Copiar a hoy", systemImage: "doc.on.doc")
                                }
                                .tint(Theme.carbs)
                            }
                            .contextMenu {
                                Button { Log.copy(e, to: Day.today, ctx, settings) } label: { Label("Copiar a hoy", systemImage: "doc.on.doc") }
                                Button { Log.upsertSaved(ctx, template(for: e)) } label: { Label("Guardar en mis alimentos", systemImage: "bookmark") }
                                Button(role: .destructive) { Log.delete(e, ctx, settings) } label: { Label("Eliminar", systemImage: "trash") }
                            }
                    }
                    Button { sheet = .search(meal) } label: {
                        Label("Agregar", systemImage: "plus").font(.subheadline.weight(.medium))
                    }
                } header: {
                    HStack {
                        Text(meal.title).font(.headline).foregroundStyle(.primary).textCase(nil)
                        Spacer()
                        Text("\(sum.kcal.k0) kcal").font(.subheadline.weight(.semibold))
                        if !items.isEmpty {
                            Menu {
                                Button { sheet = .saveMeal(meal, items) } label: { Label("Guardar como comida", systemImage: "bookmark") }
                                if day != Day.today {
                                    Button { items.forEach { Log.copy($0, to: Day.today, ctx, settings) } } label: {
                                        Label("Copiar todo a hoy", systemImage: "doc.on.doc")
                                    }
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle").font(.body)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(14)
    }

    private func template(for e: FoodEntry) -> FoodTemplate {
        if let g = e.grams, g > 0 {
            return FoodTemplate(name: e.name, baseGrams: 100, base: e.macros.scaled(100 / g), qty: g)
        }
        return FoodTemplate(name: e.name, base: e.macros.scaled(1 / max(e.servings, 0.01)), qty: 1)
    }
}

struct Hero: View {
    @Binding var day: String
    let total: Macros
    let target: Macros

    var body: some View {
        let rem = target.kcal - total.kcal
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button { day = Day.add(day, -1) } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 36)
                }
                Spacer()
                Button(Day.label(day)) { day = Day.today }
                    .font(.headline)
                Spacer()
                Button { day = Day.add(day, 1) } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 36)
                }
                .disabled(day >= Day.today)
                .opacity(day >= Day.today ? 0.3 : 1)
            }
            .buttonStyle(.borderless)
            .font(.title3.weight(.semibold))

            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(abs(rem).k0)
                        .font(.system(size: 64, weight: .bold, design: .rounded))
                        .contentTransition(.numericText())
                    Text(rem >= 0 ? "kcal restantes de \(target.kcal.k0)" : "kcal por encima de \(target.kcal.k0)")
                        .font(.subheadline.weight(.medium))
                        .opacity(0.8)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(total.kcal.k0).font(.title3.weight(.bold))
                    Text("consumidas").font(.caption).opacity(0.8)
                }
            }

            Bar(value: total.kcal, total: target.kcal, color: rem < 0 ? Theme.accent : Theme.bandInk, height: 12)

            HStack(spacing: 14) {
                MacroCol(title: "Proteína", value: total.p, target: target.p, color: Theme.protein)
                MacroCol(title: "Carbos", value: total.c, target: target.c, color: Theme.carbs)
                MacroCol(title: "Grasa", value: total.f, target: target.f, color: Theme.fat)
            }
        }
        .padding(18)
        .foregroundStyle(Theme.bandInk)
        .tint(Theme.bandInk)
    }
}

struct MacroCol: View {
    let title: String
    let value: Double
    let target: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(value.k0) / \(target.k0) g").font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
            Text(title).font(.caption).opacity(0.8)
            Bar(value: value, total: target, color: color, height: 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ActionButton: View {
    let title: String
    let icon: String
    var primary = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.title2)
                Text(title).font(.footnote.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 76)
            .foregroundStyle(primary ? Color(.systemBackground) : .primary)
            .background(primary ? Color.primary : Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.borderless)
    }
}

struct EntryRow: View {
    let entry: FoodEntry
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name).font(.body.weight(.medium)).lineLimit(2)
                Text(entry.detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(entry.kcal.k0).font(.headline)
        }
        .contentShape(Rectangle())
    }
}
