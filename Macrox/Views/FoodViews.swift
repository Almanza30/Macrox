import SwiftUI
import SwiftData

// MARK: - Quick add

struct QuickAddView: View {
    let day: String
    @State var meal: Meal
    var onDone: () -> Void

    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @State private var name = ""
    @State private var m = Macros()
    @State private var save = false

    var body: some View {
        Form {
            Section {
                TextField("Nombre (opcional)", text: $name)
            } footer: {
                Text("Tip: manda la foto de tu platillo a Claude, pídele las calorías y macros, y captúralas aquí.")
            }
            Section("Calorías y macros") {
                NumField("Calorías", value: $m.kcal, unit: "kcal")
                NumField("Proteína", value: $m.p, unit: "g")
                NumField("Carbohidratos", value: $m.c, unit: "g")
                NumField("Grasa", value: $m.f, unit: "g")
                if m.kcalFromMacros > 0 && abs(m.kcalFromMacros - m.kcal) > 5 {
                    Button("Usar \(m.kcalFromMacros.k0) kcal (calculadas de los macros)") {
                        m.kcal = m.kcalFromMacros.rounded()
                    }
                    .font(.subheadline)
                }
            }
            Section {
                MealPicker(meal: $meal)
                Toggle("Guardar en mis alimentos", isOn: $save)
            }
        }
        .navigationTitle("Quick add")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar", action: onDone) }
            ToolbarItem(placement: .confirmationAction) {
                Button("Agregar", action: add).disabled(m.kcal <= 0 && m.kcalFromMacros <= 0)
            }
        }
        .keyboardDone()
    }

    private func add() {
        var mm = m
        if mm.kcal <= 0 { mm.kcal = mm.kcalFromMacros.rounded() }
        let n = name.trimmed.isEmpty ? "Quick add" : name.trimmed
        Log.add(ctx, settings, day: day, meal: meal, name: n, grams: nil, m: mm, source: "quick")
        if save { Log.upsertSaved(ctx, FoodTemplate(name: n, base: mm, qty: 1)) }
        onDone()
    }
}

// MARK: - Portion (saved foods, scanned products, history, saved meals)

struct PortionView: View {
    let day: String
    var note: String?
    var onDone: () -> Void

    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @State private var t: FoodTemplate
    @State private var meal: Meal
    @State private var save = true

    init(template: FoodTemplate, day: String, meal: Meal, note: String? = nil, onDone: @escaping () -> Void) {
        _t = State(initialValue: template)
        _meal = State(initialValue: meal)
        self.day = day
        self.note = note
        self.onDone = onDone
    }

    var body: some View {
        Form {
            if let note {
                Section { Label(note, systemImage: "info.circle").font(.subheadline) }
            }
            Section {
                TextField("Nombre del alimento", text: $t.name)
                if let b = t.barcode { LabeledContent("Código", value: b) }
            }
            Section("Cantidad") {
                NumField(t.usesGrams ? "Cantidad" : "Porciones", value: $t.qty, unit: t.usesGrams ? "g" : "×")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        if t.usesGrams {
                            if let s = t.servingGrams, s > 0, s != 100 {
                                Chip("\(t.servingLabel ?? "1 porción") · \(s.k1) g") { t.qty = s }
                            }
                            ForEach([50.0, 100, 150, 200], id: \.self) { g in Chip("\(g.k0) g") { t.qty = g } }
                        } else {
                            ForEach([0.5, 1, 1.5, 2], id: \.self) { q in Chip("\(q.k1)×") { t.qty = q } }
                        }
                    }
                }
            }
            if t.isMeal {
                Section("Incluye") {
                    ForEach(t.components, id: \.self) { c in
                        HStack {
                            Text(c.name)
                            Spacer()
                            Text("\((c.m.kcal * t.qty).k0) kcal").foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                Section(t.usesGrams ? "Información por \(t.baseGrams!.k0) g" : "Información por porción") {
                    NumField("Calorías", value: $t.base.kcal, unit: "kcal")
                    NumField("Proteína", value: $t.base.p, unit: "g")
                    NumField("Carbohidratos", value: $t.base.c, unit: "g")
                    NumField("Grasa", value: $t.base.f, unit: "g")
                }
            }
            Section("Total") { TotalsView(m: t.total) }
            Section {
                MealPicker(meal: $meal)
                if !t.isMeal && t.savedID == nil {
                    Toggle("Guardar en mis alimentos", isOn: $save)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Agregar", action: add)
                    .disabled(t.qty <= 0 || t.name.trimmed.isEmpty || (!t.isMeal && t.base.kcal <= 0 && t.base.kcalFromMacros <= 0))
            }
        }
        .keyboardDone()
    }

    private func add() {
        if t.isMeal {
            for c in t.components {
                Log.add(ctx, settings, day: day, meal: meal, name: c.name, grams: c.grams.map { $0 * t.qty },
                        servings: c.servings * t.qty, m: c.m.scaled(t.qty), source: "comida guardada")
            }
            Log.upsertSaved(ctx, t)
        } else {
            if t.base.kcal <= 0 { t.base.kcal = t.base.kcalFromMacros.rounded() }
            Log.add(ctx, settings, day: day, meal: meal, name: t.name, grams: t.usesGrams ? t.qty : nil,
                    servings: t.usesGrams ? 1 : t.qty, m: t.total, source: t.barcode != nil ? "código" : "guardado")
            if save || t.savedID != nil { Log.upsertSaved(ctx, t) }
        }
        onDone()
    }
}

struct Chip: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }
    var body: some View {
        Button(title, action: action)
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .font(.subheadline.weight(.medium))
    }
}

// MARK: - Search: pick several foods, then add them together

struct CartItem: Identifiable, Hashable {
    var id = UUID()
    /// Where it came from (saved food, history, basic food), to toggle it from the list.
    var key: String
    var t: FoodTemplate
}

struct AddFoodView: View {
    let day: String
    let meal: Meal

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @Query(sort: \SavedFood.lastUsed, order: .reverse) private var saved: [SavedFood]
    @Query private var recent: [FoodEntry]
    @State private var q = ""
    @State private var cart: [CartItem] = []
    @State private var showCart = false

    init(day: String, meal: Meal) {
        self.day = day
        self.meal = meal
        let from = Day.add(Day.today, -90)
        _recent = Query(filter: #Predicate<FoodEntry> { $0.day >= from }, sort: \FoodEntry.createdAt, order: .reverse)
    }

    private func matches(_ s: String) -> Bool {
        let n = q.trimmed
        return n.isEmpty || s.localizedStandardContains(n)
    }

    private func toggle(_ key: String, _ t: @autoclosure () -> FoodTemplate) {
        if let i = cart.firstIndex(where: { $0.key == key }) {
            cart.remove(at: i)
        } else {
            cart.append(CartItem(key: key, t: t()))
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func row(_ key: String, title: String, subtitle: String, icon: String, _ t: @autoclosure @escaping () -> FoodTemplate) -> some View {
        let inCart = cart.contains { $0.key == key }
        return Button { toggle(key, t()) } label: {
            HStack {
                SavedRow(title: title, subtitle: subtitle, icon: icon)
                Spacer()
                Image(systemName: inCart ? "checkmark.circle.fill" : "plus.circle")
                    .font(.title3)
                    .foregroundStyle(Theme.accent)
            }
            .contentShape(Rectangle())
        }
        .tint(.primary)
    }

    var body: some View {
        let meals = saved.filter { $0.isMeal && matches($0.name) }
        let foods = saved.filter { !$0.isMeal && matches($0.name + " " + $0.brand) }
        let savedNames = Set(saved.map { $0.name.lowercased() })
        var seen = Set<String>()
        let history = Array(recent.filter { e in
            let k = e.name.lowercased()
            guard !savedNames.contains(k), !seen.contains(k), matches(e.name) else { return false }
            seen.insert(k)
            return true
        }.prefix(q.isEmpty ? 15 : 40))
        let basics = FoodDB.all.filter { matches($0.name) }
        let total = cart.reduce(Macros.zero) { $0 + $1.t.total }

        NavigationStack {
            List {
                if q.isEmpty {
                    Section {
                        NavigationLink {
                            QuickAddView(day: day, meal: meal, onDone: { dismiss() })
                        } label: {
                            Label("Quick add", systemImage: "bolt.fill")
                        }
                    } footer: {
                        Text("Toca varios alimentos para armar tu plato y agrégalos todos juntos.")
                    }
                }
                if !meals.isEmpty {
                    Section("Comidas guardadas") {
                        ForEach(meals) { s in
                            row("s-\(s.id)", title: s.name, subtitle: s.subtitle, icon: "takeoutbag.and.cup.and.straw", s.template)
                        }
                        .onDelete { idx in idx.forEach { ctx.delete(meals[$0]) }; try? ctx.save() }
                    }
                }
                if !foods.isEmpty {
                    Section("Mis alimentos") {
                        ForEach(foods) { s in
                            row("s-\(s.id)", title: s.brand.isEmpty ? s.name : "\(s.name) · \(s.brand)", subtitle: s.subtitle,
                                icon: s.barcode != nil ? "barcode" : "bookmark", s.template)
                        }
                        .onDelete { idx in idx.forEach { ctx.delete(foods[$0]) }; try? ctx.save() }
                    }
                }
                if !history.isEmpty {
                    Section("Historial") {
                        ForEach(history) { e in
                            row("h-\(e.name.lowercased())", title: e.name, subtitle: "\(e.kcal.k0) kcal · \(e.detail)", icon: "clock",
                                template(for: e))
                        }
                    }
                }
                if q.isEmpty {
                    ForEach(FoodDB.categories, id: \.self) { cat in
                        Section(cat) {
                            ForEach(basics.filter { $0.category == cat }) { b in basicRow(b) }
                        }
                    }
                } else if !basics.isEmpty {
                    Section("Alimentos básicos") {
                        ForEach(basics) { b in basicRow(b) }
                    }
                }
                if !q.isEmpty && meals.isEmpty && foods.isEmpty && history.isEmpty && basics.isEmpty {
                    ContentUnavailableView("Sin resultados", systemImage: "magnifyingglass",
                                           description: Text("Usa Quick add o escanea el código de barras."))
                }
            }
            .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: "Avena, plátano, pollo…")
            .navigationTitle("Agregar a \(meal.title.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                if !cart.isEmpty {
                    HStack {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\(cart.count) alimento\(cart.count == 1 ? "" : "s")").font(.headline)
                            Text("\(total.kcal.k0) kcal · P \(total.p.k0) · C \(total.c.k0) · G \(total.f.k0)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Revisar y agregar") { showCart = true }
                            .buttonStyle(.borderedProminent)
                            .fontWeight(.semibold)
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                    .background(.bar)
                }
            }
            .navigationDestination(isPresented: $showCart) {
                CartView(day: day, meal: meal, cart: $cart, onDone: { dismiss() })
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
            }
        }
    }

    private func basicRow(_ b: BasicFood) -> some View {
        row("b-\(b.name)", title: b.name,
            subtitle: "\(b.per100.kcal.k0) kcal / 100 g · \(b.portionLabel) = \(b.portionGrams.k0) g",
            icon: "leaf", b.template)
    }

    private func template(for e: FoodEntry) -> FoodTemplate {
        if let g = e.grams, g > 0 {
            return FoodTemplate(name: e.name, baseGrams: 100, base: e.macros.scaled(100 / g), qty: g, servingGrams: g, servingLabel: "Última vez")
        }
        return FoodTemplate(name: e.name, base: e.macros.scaled(1 / max(e.servings, 0.01)), qty: 1)
    }
}

/// Review the plate: adjust each quantity, then add everything at once.
struct CartView: View {
    let day: String
    @State var meal: Meal
    @Binding var cart: [CartItem]
    var onDone: () -> Void

    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let total = cart.reduce(Macros.zero) { $0 + $1.t.total }
        Form {
            Section {
                ForEach($cart) { $item in CartRow(t: $item.t) }
                    .onDelete { cart.remove(atOffsets: $0) }
            } footer: {
                Text("Desliza a la izquierda para quitar un alimento.")
            }
            Section("Total") { TotalsView(m: total) }
            Section { MealPicker(meal: $meal) }
        }
        .navigationTitle("Tu plato")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Agregar (\(cart.count))", action: addAll)
                    .disabled(cart.isEmpty || cart.contains { $0.t.qty <= 0 })
            }
        }
        .onChange(of: cart.isEmpty) { _, empty in if empty { dismiss() } }
        .keyboardDone()
    }

    private func addAll() {
        for item in cart {
            let t = item.t
            if t.isMeal {
                for c in t.components {
                    Log.add(ctx, settings, day: day, meal: meal, name: c.name, grams: c.grams.map { $0 * t.qty },
                            servings: c.servings * t.qty, m: c.m.scaled(t.qty), source: "comida guardada")
                }
            } else {
                Log.add(ctx, settings, day: day, meal: meal, name: t.name, grams: t.usesGrams ? t.qty : nil,
                        servings: t.usesGrams ? 1 : t.qty, m: t.total, source: t.savedID != nil ? "guardado" : "buscador")
            }
            if t.savedID != nil { Log.upsertSaved(ctx, t) }
        }
        cart = []
        onDone()
    }
}

struct CartRow: View {
    @Binding var t: FoodTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(t.name).font(.body.weight(.medium)).lineLimit(2)
                Spacer()
                Text("\(t.total.kcal.k0) kcal").font(.headline)
            }
            NumField(t.usesGrams ? "Cantidad" : "Porciones", value: $t.qty, unit: t.usesGrams ? "g" : "×")
            HStack {
                Text("P \(t.total.p.k1) · C \(t.total.c.k1) · G \(t.total.f.k1)")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                if t.usesGrams, let s = t.servingGrams, s > 0, let l = t.servingLabel {
                    Button("\(l) · \(s.k0) g") { t.qty = s }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                } else if !t.usesGrams {
                    Button("+1") { t.qty += 1 }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct SavedRow: View {
    let title: String
    let subtitle: String
    let icon: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(Theme.accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(2)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

// MARK: - Edit an entry

struct EntryEditor: View {
    let entry: FoodEntry
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx

    @State private var name: String
    @State private var grams: Double
    @State private var m: Macros
    @State private var meal: Meal
    @State private var date: Date
    private let origGrams: Double
    private let origM: Macros

    init(entry: FoodEntry) {
        self.entry = entry
        _name = State(initialValue: entry.name)
        _grams = State(initialValue: entry.grams ?? 0)
        _m = State(initialValue: entry.macros)
        _meal = State(initialValue: entry.meal)
        _date = State(initialValue: Day.date(entry.day))
        origGrams = entry.grams ?? 0
        origM = entry.macros
    }

    var body: some View {
        Form {
            Section { TextField("Nombre", text: $name) }
            if origGrams > 0 {
                Section {
                    NumField("Cantidad", value: $grams, unit: "g")
                } footer: {
                    Text("Al cambiar los gramos se recalculan las calorías y macros.")
                }
                .onChange(of: grams) { _, g in m = origM.scaled(g / origGrams) }
            }
            Section("Calorías y macros") {
                NumField("Calorías", value: $m.kcal, unit: "kcal")
                NumField("Proteína", value: $m.p, unit: "g")
                NumField("Carbohidratos", value: $m.c, unit: "g")
                NumField("Grasa", value: $m.f, unit: "g")
            }
            Section {
                MealPicker(meal: $meal)
                DatePicker("Día", selection: $date, in: ...Date(), displayedComponents: .date)
            }
            Section {
                Button("Guardar en mis alimentos") {
                    let t = origGrams > 0
                        ? FoodTemplate(name: name, baseGrams: 100, base: m.scaled(100 / max(grams, 0.01)), qty: grams)
                        : FoodTemplate(name: name, base: m, qty: 1)
                    Log.upsertSaved(ctx, t)
                    dismiss()
                }
                Button("Eliminar", role: .destructive) {
                    Log.delete(entry, ctx, settings)
                    dismiss()
                }
            }
        }
        .navigationTitle("Editar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Guardar", action: saveChanges) }
        }
        .keyboardDone()
    }

    private func saveChanges() {
        entry.name = name.trimmed.isEmpty ? entry.name : name.trimmed
        if origGrams > 0 { entry.grams = grams }
        var mm = m
        mm.kcal = mm.kcal.rounded()
        entry.macros = mm
        entry.meal = meal
        entry.day = Day.key(date)
        try? ctx.save()
        Log.sync(entry, settings)
        WidgetSync.update(ctx, settings)
        dismiss()
    }
}

// MARK: - Save a whole meal

struct SaveMealView: View {
    let meal: Meal
    let items: [FoodEntry]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @State private var name: String

    init(meal: Meal, items: [FoodEntry]) {
        self.meal = meal
        self.items = items
        _name = State(initialValue: "Mi \(meal.title.lowercased())")
    }

    var body: some View {
        let total = items.reduce(Macros.zero) { $0 + $1.macros }
        Form {
            Section("Nombre") { TextField("Nombre", text: $name) }
            Section("Incluye") {
                ForEach(items) { e in
                    HStack { Text(e.name); Spacer(); Text("\(e.kcal.k0) kcal").foregroundStyle(.secondary) }
                }
            }
            Section("Total") { TotalsView(m: total) }
        }
        .navigationTitle("Guardar comida")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Guardar") {
                    let f = SavedFood(name: name.trimmed.isEmpty ? "Comida guardada" : name.trimmed)
                    f.components = items.map { MealComponent(name: $0.name, grams: $0.grams, servings: $0.servings, m: $0.macros) }
                    f.base = total
                    f.lastQty = 1
                    ctx.insert(f)
                    try? ctx.save()
                    dismiss()
                }
            }
        }
    }
}
