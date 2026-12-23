import SwiftUI
import SwiftData
import VisionKit

struct BarcodeScanner: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    static var isAvailable: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .code128])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {
        if !vc.isScanning { try? vc.startScanning() }
    }

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) {
        vc.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        private var done = false
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !done else { return }
            for item in addedItems {
                if case .barcode(let b) = item, let v = b.payloadStringValue {
                    let digits = v.filter(\.isNumber)
                    if digits.count >= 8 {
                        done = true
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onCode(digits)
                        return
                    }
                }
            }
        }
    }
}

struct ScanView: View {
    let day: String
    let meal: Meal

    enum Phase {
        case scanning
        case loading(String)
        case found(FoodTemplate, String?)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var ctx
    @State private var phase = Phase.scanning
    @State private var manual = ""

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .scanning:
                    scanner
                case .loading(let code):
                    ProgressView("Buscando \(code)…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .found(let t, let note):
                    PortionView(template: t, day: day, meal: meal, note: note, onDone: { dismiss() })
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
                if case .found = phase {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { phase = .scanning } label: { Image(systemName: "barcode.viewfinder") }
                    }
                }
            }
        }
    }

    private var title: String {
        if case .found(let t, _) = phase { return t.name.isEmpty ? "Producto nuevo" : t.name }
        return "Escanear código"
    }

    private var scanner: some View {
        VStack(spacing: 0) {
            if BarcodeScanner.isAvailable {
                BarcodeScanner { code in Task { await lookup(code) } }
                    .ignoresSafeArea(edges: .horizontal)
            } else {
                ContentUnavailableView("Cámara no disponible", systemImage: "barcode.viewfinder",
                                       description: Text("Escribe el código de barras abajo."))
            }
            HStack {
                TextField("O escribe el código", text: $manual)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                Button("Buscar") {
                    let c = manual.filter(\.isNumber)
                    if c.count >= 8 { Task { await lookup(c) } }
                }
                .buttonStyle(.borderedProminent)
                .disabled(manual.filter(\.isNumber).count < 8)
            }
            .padding()
            .background(.bar)
        }
    }

    @MainActor
    private func lookup(_ code: String) async {
        phase = .loading(code)
        let saved = (try? ctx.fetch(FetchDescriptor<SavedFood>())) ?? []
        if let s = saved.first(where: { $0.barcode == code }) {
            phase = .found(s.template, nil)
            return
        }
        let blank = FoodTemplate(name: "", barcode: code, baseGrams: 100, base: .zero, qty: 100)
        do {
            if let p = try await FoodLookup.lookup(code) {
                let t = FoodTemplate(name: p.name, brand: p.brand, barcode: code, baseGrams: 100, base: p.per100,
                                     qty: p.servingGrams ?? 100, servingGrams: p.servingGrams)
                phase = .found(t, "Datos de Open Food Facts: compáralos con la etiqueta. Se guardará en tus alimentos para la próxima vez.")
            } else {
                phase = .found(blank, "No encontré este código. Captura los datos de la etiqueta (por 100 g) y quedará guardado para la próxima vez.")
            }
        } catch {
            phase = .found(blank, "No pude buscarlo (¿sin conexión?). Captura los datos de la etiqueta por 100 g.")
        }
    }
}
