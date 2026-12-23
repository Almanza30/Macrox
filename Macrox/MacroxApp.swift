import SwiftUI
import SwiftData

@main
struct MacroxApp: App {
    @State private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                #if DEBUG
                .modifier(DemoSeed())
                #endif
        }
        .modelContainer(for: [FoodEntry.self, SavedFood.self, WeightEntry.self])
    }
}

#if DEBUG
/// Launch with the "-seed" argument to fill 4 weeks of sample data (testing only).
struct DemoSeed: ViewModifier {
    @Environment(\.modelContext) private var ctx
    func body(content: Content) -> some View {
        content.task {
            guard ProcessInfo.processInfo.arguments.contains("-seed") else { return }
            for i in 1...28 {
                let d = Day.add(Day.today, -i)
                let kg = 82 - Double(28 - i) * 0.07 + Double((i * 7) % 5) * 0.15
                ctx.insert(WeightEntry(day: d, kg: (kg * 10).rounded() / 10, bodyFat: 22 - Double(28 - i) * 0.03))
                ctx.insert(FoodEntry(day: d, meal: .comida, name: "Demo", grams: nil, servings: 1,
                                     m: Macros(kcal: 2000 + Double((i * 37) % 200), p: 150, c: 200, f: 65), source: "demo"))
            }
            try? ctx.save()
        }
    }
}
#endif

struct RootView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var ctx
    @Environment(\.scenePhase) private var phase

    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Hoy", systemImage: "fork.knife") }
            WeightView()
                .tabItem { Label("Peso", systemImage: "scalemass") }
            PlanView()
                .tabItem { Label("Plan", systemImage: "target") }
        }
        .tint(Theme.accent)
        .onChange(of: phase, initial: true) { _, p in
            if p == .active { WidgetSync.update(ctx, settings) }
        }
    }
}
