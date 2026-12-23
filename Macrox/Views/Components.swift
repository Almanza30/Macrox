import SwiftUI
import UIKit

enum Theme {
    static let accent = Color(red: 1, green: 0.353, blue: 0.212)
    static let protein = Color(red: 1, green: 0.353, blue: 0.212)
    static let carbs = Color(red: 0.184, green: 0.49, blue: 0.882)
    static let fat = Color(red: 0.098, green: 0.663, blue: 0.455)
    static let band = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.165, green: 0.137, blue: 0.051, alpha: 1)
        : UIColor(red: 1, green: 0.824, blue: 0.247, alpha: 1) })
    static let bandInk = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 1, green: 0.824, blue: 0.247, alpha: 1)
        : UIColor(red: 0.106, green: 0.102, blue: 0.09, alpha: 1) })
}

/// Number input that keeps its own text, so typing "72." or "0,5" works naturally.
struct NumField: View {
    let title: String
    @Binding var value: Double
    var unit: String = ""

    init(_ title: String, value: Binding<Double>, unit: String = "") {
        self.title = title
        self._value = value
        self.unit = unit
    }

    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .focused($focused)
                .frame(maxWidth: 110)
            if !unit.isEmpty {
                Text(unit).foregroundStyle(.secondary).frame(minWidth: 28, alignment: .leading)
            }
        }
        .onAppear { text = Self.fmt(value) }
        .onChange(of: text) { _, t in
            let v = Double(t.replacingOccurrences(of: ",", with: ".")) ?? 0
            if v != value { value = v }
        }
        .onChange(of: value) { _, v in
            if !focused || (Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0) != v { text = Self.fmt(v) }
        }
    }

    static func fmt(_ v: Double) -> String {
        guard v != 0 else { return "" }
        let r = (v * 10).rounded() / 10
        return r == r.rounded() ? String(Int(r)) : String(r)
    }
}

struct Bar: View {
    var value: Double
    var total: Double
    var color: Color
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.18))
                Capsule().fill(color)
                    .frame(width: g.size.width * CGFloat(min(1, total > 0 ? max(0, value) / total : 0)))
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.35), value: value)
    }
}

struct TotalsView: View {
    var m: Macros
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(m.kcal.k0) kcal").font(.title2.weight(.bold))
            Spacer()
            Group {
                Text("P \(m.p.k1)").foregroundStyle(Theme.protein)
                Text("C \(m.c.k1)").foregroundStyle(Theme.carbs)
                Text("G \(m.f.k1)").foregroundStyle(Theme.fat)
            }
            .font(.subheadline.weight(.semibold))
        }
    }
}

struct MealPicker: View {
    @Binding var meal: Meal
    var body: some View {
        Picker("Comida", selection: $meal) {
            ForEach(Meal.allCases) { Text($0.title).tag($0) }
        }
    }
}

extension View {
    /// "Listo" button above the decimal keyboard (it has no return key).
    func keyboardDone() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
    }
}
