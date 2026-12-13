import SwiftUI
import WellnessModels
import WellnessServices
#if os(iOS) && canImport(VisionKit)
import VisionKit
import Vision
#endif

/// What the food editor tells the user about a scanned barcode (Q4).
enum BarcodeNotice: Equatable {
    /// Prefilled from Open Food Facts: check the values, then save.
    case foundOnline
    /// Picked from the online name search (L10) with some of the four values missing.
    case foundOnlineIncomplete
    /// No one knows this product: enter it once, the next scan finds it.
    case notFound
    /// The lookup got no answer.
    case offline
    /// One of the user's foods already has this barcode.
    case alreadySaved(String)
    /// Values read from a label photo (Q5): how many of the four.
    case labelRead(Int)
    /// A label photo where no value could be read.
    case labelNotRead

    /// The barcode lookup came back empty: the label photo is offered here.
    var offersLabelPhoto: Bool {
        switch self {
        case .notFound, .offline, .labelRead, .labelNotRead, .foundOnlineIncomplete: true
        case .foundOnline, .alreadySaved: false
        }
    }

    var text: Text {
        switch self {
        case .foundOnline: Text("barcodeFoundOnline", bundle: .module)
        case .foundOnlineIncomplete: Text("onlineFoundIncomplete", bundle: .module)
        case .notFound: Text("barcodeNotFound", bundle: .module)
        case .offline: Text("barcodeOffline", bundle: .module)
        case .alreadySaved(let name): Text("barcodeAlreadySaved \(name)", bundle: .module)
        case .labelRead(let count): Text("labelRead \(count)", bundle: .module)
        case .labelNotRead: Text("labelNotRead", bundle: .module)
        }
    }

    var systemImage: String {
        switch self {
        case .foundOnline: "checkmark.seal"
        case .foundOnlineIncomplete: "exclamationmark.circle"
        case .notFound: "questionmark.circle"
        case .offline: "wifi.slash"
        case .alreadySaved: "info.circle"
        case .labelRead: "text.viewfinder"
        case .labelNotRead: "exclamationmark.triangle"
        }
    }
}

/// A new food for the editor after a scan: prefilled from the lookup, or empty
/// with only the barcode filled.
struct ScannedFoodDraft: Identifiable {
    let id = UUID()
    let food: FoodItem
    let notice: BarcodeNotice?
}

/// The camera barcode scanner (EAN-13, EAN-8, UPC). Where the camera can't scan
/// (simulator, no permission, an older phone) it falls back to typing the number.
/// Calls `onScan` once with the digits, then closes.
struct BarcodeScannerSheet: View {
    let onScan: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var typing = false
    @State private var typed = ""
    @State private var delivered = false

    private var cameraAvailable: Bool {
        #if os(iOS) && canImport(VisionKit)
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
        #else
        false
        #endif
    }

    var body: some View {
        Group {
            if cameraAvailable && !typing {
                camera
            } else {
                manualEntry
            }
        }
        .navigationTitle(Text("scanBarcode", bundle: .module))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Text("cancel", bundle: .module) }
            }
            if cameraAvailable && !typing {
                ToolbarItem(placement: .primaryAction) {
                    Button { typing = true } label: { Text("typeBarcode", bundle: .module) }
                }
            }
        }
        .task {
            #if DEBUG
            // No camera in the simulator: `--fake-scan <digits>` delivers a scan.
            if let code = DebugBarcode.fakeScan { deliver(code) }
            #endif
        }
    }

    @ViewBuilder private var camera: some View {
        #if os(iOS) && canImport(VisionKit)
        ZStack(alignment: .bottom) {
            DataScannerView { deliver($0) }
                .ignoresSafeArea(edges: .bottom)
            VStack(spacing: 6) {
                Text("scanHint", bundle: .module)
                    .font(.headline)
                Text("barcodeOnlyNumberSent", bundle: .module)
                    .font(.caption)
            }
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity)
            .background(.regularMaterial)
        }
        #endif
    }

    private var manualEntry: some View {
        Form {
            if !cameraAvailable {
                Section {
                    Label {
                        Text("scannerUnavailable", bundle: .module)
                    } icon: {
                        Image(systemName: "camera.badge.ellipsis")
                    }
                    .foregroundStyle(.secondary)
                }
            }
            Section {
                TextField(String(localized: "barcode", bundle: .module), text: $typed)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
                    .textContentType(.none)
                    .accessibilityIdentifier("barcodeField")
                    .onSubmit { submitTyped() }
            } footer: {
                Text("barcodeOnlyNumberSent", bundle: .module)
            }
            Section {
                Button { submitTyped() } label: {
                    Text("lookUpBarcode", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                .disabled(Barcode.normalized(typed) == nil)
            }
        }
    }

    private func submitTyped() {
        guard let code = Barcode.normalized(typed) else { return }
        deliver(code)
    }

    private func deliver(_ raw: String) {
        guard !delivered, let code = Barcode.normalized(raw) else { return }
        delivered = true
        onScan(code)
        dismiss()
    }
}

#if os(iOS) && canImport(VisionKit)
/// VisionKit's live scanner, reading product barcodes only.
private struct DataScannerView: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    static let symbologies: [VNBarcodeSymbology] = [.ean13, .ean8, .upce]

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: Self.symbologies)],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onScan: (String) -> Void
        init(onScan: @escaping (String) -> Void) { self.onScan = onScan }

        func dataScanner(
            _ dataScanner: DataScannerViewController,
            didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]
        ) {
            for item in addedItems {
                if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue,
                   Barcode.normalized(payload) != nil {
                    onScan(payload)
                    return
                }
            }
        }
    }
}
#endif
