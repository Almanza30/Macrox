import WidgetKit
import SwiftUI
import UIKit

// MARK: - Timeline

struct MacrosEntry: TimelineEntry {
    let date: Date
    let s: WidgetSnapshot
}

struct Provider: TimelineProvider {
    private func entry(at date: Date) -> MacrosEntry {
        let today = SharedStore.dayKey(date)
        let s = (SharedStore.load() ?? WidgetSnapshot(day: today)).on(today)
        return MacrosEntry(date: date, s: s)
    }

    func placeholder(in context: Context) -> MacrosEntry {
        MacrosEntry(date: .now, s: WidgetSnapshot(day: SharedStore.dayKey(.now), kcal: 950, p: 70, c: 110, f: 30))
    }

    func getSnapshot(in context: Context, completion: @escaping (MacrosEntry) -> Void) {
        completion(context.isPreview && SharedStore.load() == nil ? placeholder(in: context) : entry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MacrosEntry>) -> Void) {
        let now = Date()
        let midnight = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 1, to: now)!)
        // A second entry at midnight shows the new day empty, even if the app isn't opened.
        completion(Timeline(entries: [entry(at: now), entry(at: midnight)], policy: .after(midnight)))
    }
}

// MARK: - Look

private enum W {
    static let protein = Color(red: 1, green: 0.353, blue: 0.212)
    static let carbs = Color(red: 0.184, green: 0.49, blue: 0.882)
    static let fat = Color(red: 0.098, green: 0.663, blue: 0.455)
    static let ink = Color.primary
}

private func n(_ v: Double) -> String { Int(v.rounded()).formatted() }

/// "faltan 120" or "+35" when over the target.
private func left(_ eaten: Double, _ target: Double) -> (value: String, over: Bool) {
    let r = target - eaten
    return r >= 0 ? (n(r), false) : ("+" + n(-r), true)
}

private struct MiniBar: View {
    let value: Double, total: Double, color: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.2))
                Capsule().fill(color).frame(width: g.size.width * min(1, total > 0 ? max(0, value) / total : 0))
            }
        }
        .frame(height: 5)
    }
}

private struct MacroLine: View {
    let label: String, eaten: Double, target: Double, color: Color
    var body: some View {
        let l = left(eaten, target)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(label).font(.caption2.weight(.semibold)).opacity(0.75)
                Spacer(minLength: 2)
                Text(l.value + " g").font(.caption.weight(.bold)).foregroundStyle(l.over ? W.protein : W.ink)
            }
            MiniBar(value: eaten, total: target, color: color)
        }
    }
}

struct MacrosWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    /// White in light mode, black in dark mode.
    private var background: Color { scheme == .dark ? .black : .white }
    let entry: MacrosEntry

    var body: some View {
        let s = entry.s
        let k = left(s.kcal, s.tKcal)
        switch family {
        case .accessoryCircular:
            Gauge(value: min(s.kcal, s.tKcal), in: 0...max(s.tKcal, 1)) {
                Text("kcal")
            } currentValueLabel: {
                Text(k.over ? k.value : shortK(s.tKcal - s.kcal))
            }
            .gaugeStyle(.accessoryCircular)
            .containerBackground(.clear, for: .widget)

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(k.over ? "\(k.value) kcal de más" : "Faltan \(k.value) kcal")
                    .font(.headline).widgetAccentable()
                Text("P \(left(s.p, s.tP).value) · C \(left(s.c, s.tC).value) · G \(left(s.f, s.tF).value) g")
                    .font(.caption)
            }
            .containerBackground(.clear, for: .widget)

        case .accessoryInline:
            Text("\(k.over ? k.value : "Faltan " + k.value) kcal · P\(left(s.p, s.tP).value) C\(left(s.c, s.tC).value) G\(left(s.f, s.tF).value)")
                .containerBackground(.clear, for: .widget)

        case .systemMedium:
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.12), lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: min(1, s.tKcal > 0 ? s.kcal / s.tKcal : 0))
                        .stroke(k.over ? W.protein : W.ink, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(k.value).font(.system(size: 26, weight: .bold, design: .rounded)).minimumScaleFactor(0.6)
                        Text(k.over ? "de más" : "kcal faltan").font(.caption2).opacity(0.75)
                    }
                    .padding(6)
                }
                .frame(width: 112, height: 112)
                VStack(alignment: .leading, spacing: 8) {
                    MacroLine(label: "Proteína", eaten: s.p, target: s.tP, color: W.protein)
                    MacroLine(label: "Carbos", eaten: s.c, target: s.tC, color: W.carbs)
                    MacroLine(label: "Grasa", eaten: s.f, target: s.tF, color: W.fat)
                }
            }
            .foregroundStyle(W.ink)
            .containerBackground(background, for: .widget)

        default: // systemSmall
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(k.over ? "De más" : "Faltan").font(.caption2.weight(.semibold)).opacity(0.75)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(k.value).font(.system(size: 30, weight: .bold, design: .rounded)).minimumScaleFactor(0.6)
                            .foregroundStyle(k.over ? W.protein : W.ink)
                        Text("kcal").font(.caption.weight(.semibold))
                    }
                }
                Spacer(minLength: 0)
                MacroLine(label: "P", eaten: s.p, target: s.tP, color: W.protein)
                MacroLine(label: "C", eaten: s.c, target: s.tC, color: W.carbs)
                MacroLine(label: "G", eaten: s.f, target: s.tF, color: W.fat)
            }
            .foregroundStyle(W.ink)
            .containerBackground(background, for: .widget)
        }
    }

    private func shortK(_ v: Double) -> String {
        v >= 1000 ? String(format: "%.1fk", v / 1000) : n(v)
    }
}

// MARK: - Widget

struct MacrosWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MacrosWidget", provider: Provider()) { entry in
            MacrosWidgetView(entry: entry)
        }
        .configurationDisplayName("Macros de hoy")
        .description("Lo que te falta de calorías y macros hoy.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

@main
struct MacroxWidgetBundle: WidgetBundle {
    var body: some Widget { MacrosWidget() }
}
