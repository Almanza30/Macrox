import SwiftUI
import SwiftData
import Charts

struct WeightView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @Query(sort: \WeightEntry.day) private var weights: [WeightEntry]

    @State private var date = Date()
    @State private var kg = 0.0
    @State private var bf = 0.0
    @State private var range = 90
    @State private var importing = false
    @State private var message: String?

    var body: some View {
        let week = Engine.weeklyAverage(weights)
        let prevWeek = Engine.weeklyAverage(weights, endingAt: Day.add(Day.today, -7))
        let plan = settings.plan

        NavigationStack {
            List {
                Section("Registrar") {
                    DatePicker("Fecha", selection: $date, in: ...Date(), displayedComponents: .date)
                    NumField("Peso", value: $kg, unit: "kg")
                    NumField("% de grasa (opcional)", value: $bf, unit: "%")
                    Button {
                        Log.saveWeight(ctx, settings, day: Day.key(date), kg: kg, bodyFat: bf > 0 ? bf : nil)
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        message = "Peso guardado"
                    } label: {
                        Text(existing == nil ? "Guardar" : "Actualizar").frame(maxWidth: .infinity).fontWeight(.semibold)
                    }
                    .disabled(!(kg > 20 && kg < 400) || bf < 0 || bf > 70)
                }

                Section {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        Stat(title: "Promedio semanal", value: week.kg.map { "\($0.k1) kg" } ?? "—",
                             sub: weekChange(week.kg, prevWeek.kg), highlight: true)
                        Stat(title: "% grasa (prom. semanal)", value: week.bf.map { "\($0.k1) %" } ?? "—",
                             sub: weekChange(week.bf, prevWeek.bf, unit: "%"))
                        if let k = week.kg, let b = week.bf {
                            Stat(title: "Masa magra", value: "\((k * (1 - b / 100)).k1) kg", sub: "Grasa: \((k * b / 100).k1) kg")
                        }
                        Stat(title: "Pesajes", value: "\(weights.count)", sub: weights.last.map { "Último: \(Day.label($0.day).lowercased())" } ?? "")
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                if let goal = plan.goalWeight {
                    Section("Meta") { GoalProgress(plan: plan, current: week.kg ?? weights.last?.kg, goal: goal) }
                }

                Section {
                    Picker("Rango", selection: $range) {
                        Text("1M").tag(30); Text("3M").tag(90); Text("6M").tag(180); Text("1A").tag(365)
                    }
                    .pickerStyle(.segmented)
                    WeightChart(weights: weights, days: range, goal: plan.goalWeight)
                } footer: {
                    Text("Puntos: pesajes diarios. Línea: promedio de 7 días, que es el que se usa para la meta y los cálculos.")
                }

                Section("Historial") {
                    if weights.isEmpty {
                        Text("Aún no registras tu peso.").foregroundStyle(.secondary)
                    }
                    let recent = Array(weights.reversed().prefix(90))
                    ForEach(recent) { w in
                        HStack {
                            Text(Day.label(w.day))
                            Spacer()
                            if let b = w.bodyFat { Text("\(b.k1) %").foregroundStyle(.secondary) }
                            Text("\(w.kg.k1) kg").fontWeight(.semibold).frame(minWidth: 70, alignment: .trailing)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { date = Day.date(w.day) }
                    }
                    .onDelete { idx in idx.forEach { Log.deleteWeight(recent[$0], ctx, settings) } }
                }
            }
            .navigationTitle("Peso")
            .toolbar {
                if plan.healthSync {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            Task { await importFromHealth() }
                        } label: {
                            if importing { ProgressView() } else { Label("Importar de Salud", systemImage: "heart.text.square") }
                        }
                        .disabled(importing)
                    }
                }
            }
            .keyboardDone()
            .onAppear(perform: loadForDate)
            .onChange(of: date) { _, _ in loadForDate() }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private var existing: WeightEntry? {
        let d = Day.key(date)
        return weights.first { $0.day == d }
    }

    private func loadForDate() {
        if let w = existing {
            kg = w.kg
            bf = w.bodyFat ?? 0
        } else {
            kg = 0
            // Keep the last body fat as a starting point; most people log it less often.
            bf = 0
        }
    }

    private func weekChange(_ now: Double?, _ before: Double?, unit: String = "kg") -> String {
        guard let n = now, let b = before else { return "" }
        let d = n - b
        return "\(d > 0 ? "+" : "")\(d.k1) \(unit) vs. semana pasada"
    }

    private func importFromHealth() async {
        importing = true
        defer { importing = false }
        do {
            let data = try await HealthService.shared.importWeights(days: 365)
            var n = 0
            for (day, v) in data {
                let current = weights.first { $0.day == day }
                guard let kgv = v.kg ?? current?.kg else { continue }
                let bfv = v.bf ?? current?.bodyFat
                if current?.kg == kgv && current?.bodyFat == bfv { continue }
                Log.saveWeight(ctx, settings, day: day, kg: (kgv * 10).rounded() / 10, bodyFat: bfv.map { ($0 * 10).rounded() / 10 }, toHealth: false)
                n += 1
            }
            message = n == 0 ? "No hay pesajes nuevos en Salud." : "Importé \(n) día\(n == 1 ? "" : "s") de Salud."
            loadForDate()
        } catch {
            message = "No pude leer Salud. Revisa los permisos en Ajustes › Salud › Acceso a datos."
        }
    }
}

struct Stat: View {
    let title: String
    let value: String
    var sub: String = ""
    var highlight = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).opacity(0.75)
            Text(value).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(sub.isEmpty ? " " : sub).font(.caption2).opacity(0.75).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .foregroundStyle(highlight ? Theme.bandInk : .primary)
        .background(highlight ? Theme.band : Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

struct GoalProgress: View {
    let plan: PlanSettings
    let current: Double?
    let goal: Double

    var body: some View {
        let start = plan.startWeight
        let pct = Engine.progress(plan, current: current)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(pct.map { "\(Int(($0 * 100).rounded())) %" } ?? "—")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                Text("completado").foregroundStyle(.secondary)
                Spacer()
                Text("Meta: \(goal.k1) kg").font(.subheadline.weight(.semibold))
            }
            Bar(value: pct ?? 0, total: 1, color: Theme.fat, height: 10)
            if let s = start, let c = current {
                let done = abs(c - s), left = goal - c
                HStack {
                    Text("Inicio \(s.k1) kg").foregroundStyle(.secondary)
                    Spacer()
                    Text("Ahora \(c.k1) kg (prom. 7 días)").foregroundStyle(.secondary)
                }
                .font(.caption)
                Text(summary(done: done, left: left)).font(.subheadline)
            } else {
                Text("Define tu meta y peso inicial en la pestaña Plan.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func summary(done: Double, left: Double) -> String {
        if abs(left) < 0.1 { return "¡Llegaste a tu meta!" }
        var s = "Llevas \(done.k1) kg; faltan \(abs(left).k1) kg."
        if plan.rate > 0 && plan.goalType != .mantenimiento {
            let weeks = abs(left) / plan.rate
            if let eta = Calendar.current.date(byAdding: .day, value: Int((weeks * 7).rounded()), to: .now) {
                s += " A tu ritmo, alrededor del \(eta.formatted(.dateTime.day().month(.wide).year().locale(Day.es)))."
            }
        }
        return s
    }
}

struct WeightChart: View {
    let weights: [WeightEntry]
    let days: Int
    let goal: Double?

    var body: some View {
        let from = Day.add(Day.today, -(days - 1))
        let pts = weights.filter { $0.day >= from }
        let trend = Engine.trend(weights).filter { $0.day >= from }
        if pts.count < 2 {
            Text("Registra tu peso varios días para ver la gráfica.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 160)
        } else {
            let ys = pts.map(\.kg)
            let lo0 = ys.min()! - 0.5, hi0 = ys.max()! + 0.5
            // Show the goal line only when it's close enough not to flatten the chart.
            let showGoal = goal.map { $0 > lo0 - 3 && $0 < hi0 + 3 } ?? false
            let lo = showGoal ? min(lo0, goal! - 0.3) : lo0
            let hi = showGoal ? max(hi0, goal! + 0.3) : hi0
            Chart {
                ForEach(pts) { w in
                    PointMark(x: .value("Día", Day.date(w.day)), y: .value("Peso", w.kg))
                        .foregroundStyle(Color.secondary.opacity(0.5))
                        .symbolSize(24)
                }
                ForEach(trend) { p in
                    LineMark(x: .value("Día", Day.date(p.day)), y: .value("Promedio", p.kg))
                        .foregroundStyle(Theme.accent)
                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                        .interpolationMethod(.monotone)
                }
                if showGoal, let g = goal {
                    RuleMark(y: .value("Meta", g))
                        .foregroundStyle(Theme.fat)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .annotation(position: .top, alignment: .leading) {
                            Text("Meta \(g.k1)").font(.caption2).foregroundStyle(Theme.fat)
                        }
                }
            }
            .chartYScale(domain: lo...hi)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(Day.es))
                }
            }
            .frame(height: 220)
            .padding(.vertical, 6)
        }
    }
}
