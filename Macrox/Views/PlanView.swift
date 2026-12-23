import SwiftUI
import SwiftData

/// Shared data the plan screens need: weights and the last ~5 weeks of food.
struct PlanData {
    let weights: [WeightEntry]
    let intake: [String: Macros]
    let plan: PlanSettings

    var current: Double? { Engine.currentWeight(weights) }
    var result: TDEEResult { Engine.estimate(intake: intake, weights: weights, plan: plan) }
    var suggested: Macros { Engine.targets(tdee: result.tdee, plan: plan, weight: current) }

    /// Averages over the last 7 complete days that have food logged.
    var lastWeek: (avg: Macros, days: Int) {
        let from = Day.add(Day.today, -7), to = Day.add(Day.today, -1)
        let days = intake.filter { $0.key >= from && $0.key <= to && $0.value.kcal > 0 }.map(\.value)
        guard !days.isEmpty else { return (.zero, 0) }
        return (days.reduce(.zero, +).scaled(1 / Double(days.count)), days.count)
    }
}

struct PlanView: View {
    @Environment(AppSettings.self) private var settings
    @Query(sort: \WeightEntry.day) private var weights: [WeightEntry]
    @Query private var entries: [FoodEntry]
    @State private var showCheckIn = false
    @State private var healthError: String?

    init() {
        let from = Day.add(Day.today, -35)
        _entries = Query(filter: #Predicate<FoodEntry> { $0.day >= from })
    }

    var body: some View {
        @Bindable var settings = settings
        let data = PlanData(weights: weights, intake: Engine.intakeByDay(entries), plan: settings.plan)
        let r = data.result
        let week = data.lastWeek

        NavigationStack {
            Form {
                // Goal
                Section {
                    Picker("Objetivo", selection: $settings.plan.goalType) {
                        ForEach(GoalType.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: settings.plan.goalType) { _, g in
                        if !g.rates.contains(settings.plan.rate) { settings.plan.rate = g.defaultRate }
                    }
                    if settings.plan.goalType != .mantenimiento {
                        Picker("Ritmo", selection: $settings.plan.rate) {
                            ForEach(settings.plan.goalType.rates, id: \.self) { rate in
                                Text("\(settings.plan.goalType == .deficit ? "−" : "+")\(rate.formatted()) kg/semana").tag(rate)
                            }
                        }
                    }
                    NumField("Peso meta", value: Binding(
                        get: { settings.plan.goalWeight ?? 0 },
                        set: { v in
                            settings.plan.goalWeight = v > 0 ? v : nil
                            if v > 0 && settings.plan.startWeight == nil, let c = data.current {
                                settings.plan.startWeight = (c * 10).rounded() / 10
                                settings.plan.startDay = Day.today
                            }
                        }), unit: "kg")
                    NumField("Peso inicial", value: Binding(
                        get: { settings.plan.startWeight ?? 0 },
                        set: { settings.plan.startWeight = $0 > 0 ? $0 : nil }), unit: "kg")
                    if let c = data.current {
                        Button("Usar mi promedio actual (\(c.k1) kg) como inicio") {
                            settings.plan.startWeight = (c * 10).rounded() / 10
                            settings.plan.startDay = Day.today
                        }
                        .font(.subheadline)
                    }
                } header: {
                    Text("Objetivo")
                } footer: {
                    Text("El avance hacia tu meta usa tu promedio de peso de los últimos 7 días.")
                }

                // Targets
                Section {
                    TargetsGrid(m: settings.plan.targets)
                    if Engine.checkInDue(settings.plan) || !settings.plan.configured {
                        Button {
                            showCheckIn = true
                        } label: {
                            Label(settings.plan.configured ? "Hacer revisión semanal" : "Calcular mis metas",
                                  systemImage: "wand.and.stars")
                                .fontWeight(.semibold)
                        }
                    } else {
                        Button("Recalcular ahora") { showCheckIn = true }
                    }
                    NavigationLink("Ajustar metas a mano") { ManualTargetsView() }
                } header: {
                    Text("Metas diarias")
                } footer: {
                    if let last = settings.plan.lastCheckIn {
                        Text("Última revisión: \(Day.label(last).lowercased()). Próxima: cada \(Engine.weekdays[settings.plan.checkInWeekday - 1]).")
                    }
                }

                // Maintenance estimate
                Section {
                    LabeledContent("Mantenimiento estimado", value: "\(r.tdee.k0) kcal")
                    LabeledContent("Basado en tus datos", value: "\(Int((r.confidence * 100).rounded())) %")
                    if let a = r.avgIntake { LabeledContent("Promedio consumido (4 sem.)", value: "\(a.k0) kcal") }
                    if let w = r.weeklyChange { LabeledContent("Cambio de peso", value: "\(w > 0 ? "+" : "")\(w.k1) kg/sem") }
                    LabeledContent("Días registrados · pesajes", value: "\(r.loggedDays) · \(r.weighIns)")
                } header: {
                    Text("Gasto calórico")
                } footer: {
                    Text("Compara lo que comes con cómo cambia tu peso en las últimas 4 semanas. Al inicio se apoya en la fórmula de tu perfil (\(r.prior.k0) kcal) y conforme registras, pesa más tu información real. Registra todo lo que comes y pésate seguido para que sea preciso.")
                }

                // Last week
                Section("Últimos 7 días (promedio)") {
                    if week.days == 0 {
                        Text("Sin días registrados todavía.").foregroundStyle(.secondary)
                    } else {
                        WeekCompare(avg: week.avg, target: settings.plan.targets, days: week.days)
                    }
                }

                // Profile
                Section {
                    Picker("Sexo", selection: $settings.plan.sex) {
                        ForEach(Sex.allCases) { Text($0.title).tag($0) }
                    }
                    Stepper("Edad: \(settings.plan.age) años", value: $settings.plan.age, in: 14...90)
                    NumField("Estatura", value: $settings.plan.heightCm, unit: "cm")
                    Picker("Actividad", selection: $settings.plan.activity) {
                        Text("Sedentaria").tag(1.2)
                        Text("Ligera (1–3 días)").tag(1.375)
                        Text("Moderada (3–5 días)").tag(1.55)
                        Text("Alta (6–7 días)").tag(1.725)
                        Text("Muy alta").tag(1.9)
                    }
                    NumField("Mantenimiento inicial", value: Binding(
                        get: { settings.plan.initialTDEE ?? 0 },
                        set: { settings.plan.initialTDEE = $0 > 0 ? $0 : nil }), unit: "kcal")
                } header: {
                    Text("Perfil")
                } footer: {
                    Text("Solo sirve para el primer cálculo. Si ya conoces tu mantenimiento (por ejemplo, de MacroFactor), escríbelo en “Mantenimiento inicial”.")
                }

                // Macro preferences
                Section {
                    Stepper("Proteína: \(settings.plan.proteinPerKg.formatted(.number.precision(.fractionLength(1)))) g por kg",
                            value: $settings.plan.proteinPerKg, in: 1.0...3.0, step: 0.1)
                    Stepper("Grasa: \(Int(settings.plan.fatPercent)) % de las calorías",
                            value: $settings.plan.fatPercent, in: 15...45, step: 1)
                    Picker("Revisión semanal", selection: $settings.plan.checkInWeekday) {
                        ForEach(1...7, id: \.self) { Text(Engine.weekdays[$0 - 1].capitalized).tag($0) }
                    }
                } header: {
                    Text("Reparto de macros")
                } footer: {
                    Text("Los carbohidratos son lo que resta de las calorías. Cada semana se recalculan las metas según tu objetivo: déficit, mantenimiento o volumen.")
                }

                // Health
                Section {
                    if HealthService.shared.available {
                        Toggle("Sincronizar con Salud", isOn: Binding(
                            get: { settings.plan.healthSync },
                            set: { on in
                                if on {
                                    Task {
                                        do {
                                            try await HealthService.shared.requestAuth()
                                            settings.plan.healthSync = true
                                        } catch {
                                            healthError = error.localizedDescription.contains("entitlement")
                                                ? "Esta instalación no tiene permiso para usar Apple Salud. Pasa al instalar con AltStore o SideStore, que no conservan ese permiso. Instálala desde Xcode para usar Salud; todo lo demás funciona igual."
                                                : "No se pudo activar Salud: \(error.localizedDescription)"
                                        }
                                    }
                                } else {
                                    settings.plan.healthSync = false
                                }
                            }))
                    } else {
                        Text("Apple Salud no está disponible en este dispositivo.").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Apple Salud")
                } footer: {
                    Text("Guarda en Salud las calorías y macros de lo que registres, y tu peso y % de grasa. En la pestaña Peso puedes importar pesajes de tu báscula.")
                }
            }
            .navigationTitle("Plan")
            .keyboardDone()
            .sheet(isPresented: $showCheckIn) { NavigationStack { CheckInView() } }
            .alert(healthError ?? "", isPresented: Binding(get: { healthError != nil }, set: { if !$0 { healthError = nil } })) {
                Button("OK", role: .cancel) {}
            }
        }
    }
}

struct TargetsGrid: View {
    let m: Macros
    var body: some View {
        HStack {
            cell("\(m.kcal.k0)", "kcal", .primary)
            cell("\(m.p.k0) g", "Proteína", Theme.protein)
            cell("\(m.c.k0) g", "Carbos", Theme.carbs)
            cell("\(m.f.k0) g", "Grasa", Theme.fat)
        }
        .padding(.vertical, 4)
    }
    private func cell(_ v: String, _ t: String, _ c: Color) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.headline).foregroundStyle(c)
            Text(t).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct WeekCompare: View {
    let avg: Macros
    let target: Macros
    let days: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row("Calorías", avg.kcal, target.kcal, "kcal", Theme.accent)
            row("Proteína", avg.p, target.p, "g", Theme.protein)
            row("Carbohidratos", avg.c, target.c, "g", Theme.carbs)
            row("Grasa", avg.f, target.f, "g", Theme.fat)
            Text("\(days) día\(days == 1 ? "" : "s") con registros").font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
    private func row(_ t: String, _ v: Double, _ goal: Double, _ u: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(t).font(.subheadline)
                Spacer()
                Text("\(v.k0) / \(goal.k0) \(u)").font(.subheadline.weight(.semibold))
            }
            Bar(value: v, total: goal, color: c, height: 6)
        }
    }
}

// MARK: - Weekly check-in

struct CheckInView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WeightEntry.day) private var weights: [WeightEntry]
    @Query private var entries: [FoodEntry]

    init() {
        let from = Day.add(Day.today, -35)
        _entries = Query(filter: #Predicate<FoodEntry> { $0.day >= from })
    }

    var body: some View {
        let data = PlanData(weights: weights, intake: Engine.intakeByDay(entries), plan: settings.plan)
        let r = data.result
        let new = data.suggested
        let old = settings.plan.targets
        let week = Engine.weeklyAverage(weights)
        let prev = Engine.weeklyAverage(weights, endingAt: Day.add(Day.today, -7))

        Form {
            Section {
                LabeledContent("Objetivo", value: goalText)
                LabeledContent("Mantenimiento estimado", value: "\(r.tdee.k0) kcal")
                if let k = week.kg {
                    LabeledContent("Peso promedio (7 días)", value: "\(k.k1) kg")
                }
                if let k = week.kg, let p = prev.kg {
                    LabeledContent("Cambio vs. semana pasada", value: "\(k - p > 0 ? "+" : "")\((k - p).k1) kg")
                }
                if let w = r.weeklyChange {
                    LabeledContent("Tendencia (4 semanas)", value: "\(w > 0 ? "+" : "")\(w.k1) kg/sem")
                }
            } header: {
                Text("Resumen")
            } footer: {
                if r.confidence < 0.3 {
                    Text("Todavía hay pocos datos, así que el cálculo se basa sobre todo en tu perfil. Mejora conforme registras comida y peso.")
                }
            }

            Section("Nuevas metas diarias") {
                compare("Calorías", old.kcal, new.kcal, "kcal")
                compare("Proteína", old.p, new.p, "g")
                compare("Carbohidratos", old.c, new.c, "g")
                compare("Grasa", old.f, new.f, "g")
            }

            Section {
                Button {
                    settings.plan.targets = new
                    settings.plan.configured = true
                    settings.plan.lastCheckIn = Day.today
                    dismiss()
                } label: {
                    Text("Aplicar nuevas metas").frame(maxWidth: .infinity).fontWeight(.semibold)
                }
                Button("Mantener mis metas actuales") {
                    settings.plan.configured = true
                    settings.plan.lastCheckIn = Day.today
                    dismiss()
                }
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Revisión semanal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
        }
    }

    private var goalText: String {
        let p = settings.plan
        switch p.goalType {
        case .mantenimiento: return "Mantener"
        case .deficit: return "Déficit −\(p.rate.formatted()) kg/sem"
        case .volumen: return "Volumen +\(p.rate.formatted()) kg/sem"
        }
    }

    private func compare(_ t: String, _ a: Double, _ b: Double, _ u: String) -> some View {
        HStack {
            Text(t)
            Spacer()
            Text("\(a.k0)").foregroundStyle(.secondary).strikethrough(abs(a - b) >= 1)
            Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
            Text("\(b.k0) \(u)").fontWeight(.semibold)
        }
    }
}

struct ManualTargetsView: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        let t = settings.plan.targets
        Form {
            Section {
                NumField("Calorías", value: $settings.plan.targets.kcal, unit: "kcal")
                NumField("Proteína", value: $settings.plan.targets.p, unit: "g")
                NumField("Carbohidratos", value: $settings.plan.targets.c, unit: "g")
                NumField("Grasa", value: $settings.plan.targets.f, unit: "g")
            } footer: {
                Text("Tus macros suman \(t.kcalFromMacros.k0) kcal. La próxima revisión semanal te propondrá nuevas metas; puedes aceptarlas o mantener éstas.")
            }
            Section {
                Button("Cuadrar carbohidratos con las calorías") {
                    settings.plan.targets.c = max(0, ((t.kcal - 4 * t.p - 9 * t.f) / 4).rounded())
                }
            }
        }
        .navigationTitle("Metas a mano")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { settings.plan.configured = true }
        .keyboardDone()
    }
}
