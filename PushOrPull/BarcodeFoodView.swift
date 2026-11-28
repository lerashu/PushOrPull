import SwiftUI
import AVFoundation
import VisionKit
import Vision

@MainActor final class ProductLookup: ObservableObject {
    @Published var loading = false
    @Published var product: PackagedProduct?
    @Published var errorKey: String?
    private var lastRequest = Date.distantPast
    private let session: URLSession
    init() { let config = URLSessionConfiguration.ephemeral; config.timeoutIntervalForRequest = 15; config.timeoutIntervalForResource = 20; config.httpCookieStorage = nil; session = URLSession(configuration:config) }
    func fetch(barcode: String,language: String) async {
        guard !loading else { return }
        product = nil; errorKey = nil
        guard PackagedProduct.validBarcode(barcode) else { errorKey = "invalidBarcode"; return }
        guard Date().timeIntervalSince(lastRequest) >= 2 else { errorKey = "barcodeRateLimit"; return }
        loading = true; lastRequest = Date(); defer { loading = false }
        var components = URLComponents(string:"https://world.openfoodfacts.org/api/v2/product/\(barcode).json")!
        components.queryItems = [URLQueryItem(name:"fields",value:"code,product_name,product_name_\(language),brands,nutriments,nutrition_data_per")]
        var request = URLRequest(url:components.url!); request.setValue("PushOrPull/1.0 (iOS; barcode nutrition lookup)",forHTTPHeaderField:"User-Agent"); request.setValue("application/json",forHTTPHeaderField:"Accept")
        do {
            // Stream with a hard limit rather than allocating an unbounded provider response.
            let (bytes,response) = try await session.bytes(for:request)
            guard let response = response as? HTTPURLResponse else { throw ProductFailure.unavailable }
            if response.statusCode == 429 { throw ProductFailure.rateLimited }
            guard response.statusCode == 200 else { if response.statusCode == 404 { throw ProductFailure.missing }; throw ProductFailure.unavailable }
            var data = Data()
            for try await byte in bytes { guard data.count < 1_000_000 else { throw ProductFailure.incomplete }; data.append(byte) }
            product = try PackagedProduct.decode(data,barcode:barcode,language:language)
        } catch ProductFailure.missing { errorKey = "barcodeNotFound" }
          catch ProductFailure.incomplete { errorKey = "barcodeIncomplete" }
          catch ProductFailure.rateLimited { errorKey = "barcodeRateLimit" }
          catch { errorKey = "barcodeUnavailable" }
    }
}
struct BarcodeFoodView: View {
    @EnvironmentObject var state: AppState
    @StateObject private var lookup = ProductLookup()
    @State private var code = ""
    @State private var scanning = false
    @State private var grams = 100.0
    @State private var unit = "g"
    @State private var verified = false
    @State private var showingCached = false
    private var product: PackagedProduct? { lookup.product.flatMap { $0.barcode == code ? $0:nil } ?? (showingCached ? state.features.products.first(where:{ $0.barcode == code }):nil) }
    var body: some View {
        Form {
            Section {
                Text(state.t("barcodeNote")).font(.footnote)
                TextField(state.t("barcodeNumber"),text:$code).keyboardType(.numberPad).onChange(of:code) { _,value in verified = false; showingCached = false; lookup.product = nil; lookup.errorKey = nil; let ascii = String(value.map { c in if let digit = c.wholeNumberValue,(0...9).contains(digit) { return Character(String(digit)) }; return c }).trimmingCharacters(in:.whitespacesAndNewlines); if ascii != value { code = ascii }; if value.count > 14 { code = String(value.prefix(14)) } }
                Button(state.t("barcodeSearch")) { search() }.disabled(lookup.loading || !PackagedProduct.validBarcode(code))
                Button(state.t("scanBarcode")) {
                    Task {
                        guard DataScannerViewController.isSupported else { state.message = state.t("scannerUnavailable"); return }
                        let allowed = await AVCaptureDevice.requestAccess(for:.video)
                        if allowed { scanning = true } else { state.message = state.t("cameraDenied") }
                    }
                }.disabled(lookup.loading)
                if state.features.products.contains(where:{ $0.barcode == code }) { Button(state.t("useCachedProduct")) { lookup.product = nil; showingCached = true } }
                if lookup.loading { ProgressView() }
                if let key = lookup.errorKey { Text(state.t(key)).foregroundStyle(.secondary) }
            }
            if let product {
                Section(product.name) {
                    if !product.brand.isEmpty { Text(product.brand).font(.caption) }
                    Text(state.t("barcodePer100") + " · \(Int(product.calories)) kcal").font(.headline)
                    MacroView(protein:product.protein,carbs:product.carbs,fat:product.fat)
                    Text(product.fetchedAt,style:.date).font(.caption)
                    LabeledContent(state.t("barcodeAmount")) { TextField("100",value:$grams,format:.number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                    Picker(state.t("barcodeUnit"),selection:$unit) { Text("g").tag("g"); Text("mL").tag("mL") }.pickerStyle(.segmented)
                    Toggle(state.t("barcodeVerified"),isOn:$verified)
                    if let nutrition = product.nutrition(grams:grams) {
                        Text("\(Int(nutrition.calories)) kcal").font(.title2.bold())
                        MacroView(protein:nutrition.protein,carbs:nutrition.carbs,fat:nutrition.fat)
                    }
                    Button(state.t("recordFood")) { state.recordProduct(product,grams:grams,unit:unit); verified = false }.disabled(!verified || product.nutrition(grams:grams) == nil)
                }
            }
            Section {
                Link("Open Food Facts · ODbL",destination:URL(string:"https://world.openfoodfacts.org/terms-of-use")!)
                Text(state.t("barcodeSourceNote")).font(.footnote).foregroundStyle(.secondary)
                Link(state.t("notificationSystemSettings"),destination:URL(string:UIApplication.openSettingsURLString)!)
            }
            if !state.features.productRecords.isEmpty {
                Section(state.t("foodHistory")) {
                    ForEach(Array(state.features.productRecords.sorted { $0.date > $1.date }.prefix(100))) { record in
                        HStack {
                            VStack(alignment:.leading) { Text(record.product.name); Text("\(record.grams.formatted()) \(record.unit ?? "g") · \(Int(record.product.nutrition(grams:record.grams)?.calories ?? 0)) kcal").font(.caption); Text(record.date,style:.date).font(.caption) }
                            Spacer()
                            Button(role:.destructive) { state.features.productRecords.removeAll { $0.id == record.id } } label: { Image(systemName:"trash") }.buttonStyle(.borderless)
                        }
                    }
                }
            }
        }.navigationTitle(state.t("barcodeTitle"))
            .sheet(isPresented:$scanning) {
                NavigationStack {
                    BarcodeScanner(onCode:{ scanned in code = scanned; scanning = false; search() },onFailure:{ scanning = false; state.message = state.t("scannerUnavailable") })
                        .ignoresSafeArea(edges:.bottom).navigationTitle(state.t("scanBarcode"))
                        .toolbar { ToolbarItem(placement:.cancellationAction) { Button(state.t("cancel")) { scanning = false } } }
                }
            }
    }
    private func search() {
        showingCached = false; verified = false
        Task { await lookup.fetch(barcode:code,language:state.resolvedLanguage); if let product = lookup.product { state.cacheProduct(product) } }
    }
}
struct BarcodeScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    let onFailure: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onCode:onCode,onFailure:onFailure) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(recognizedDataTypes:[.barcode(symbologies:[.ean8,.ean13])],qualityLevel:.balanced,recognizesMultipleItems:false,isHighFrameRateTrackingEnabled:false,isPinchToZoomEnabled:true,isGuidanceEnabled:true,isHighlightingEnabled:true)
        controller.delegate = context.coordinator
        do { try controller.startScanning() } catch { DispatchQueue.main.async { onFailure() } }
        return controller
    }
    func updateUIViewController(_ controller: DataScannerViewController,context: Context) { }
    static func dismantleUIViewController(_ controller: DataScannerViewController,coordinator: Coordinator) { controller.stopScanning() }
    final class Coordinator: NSObject,DataScannerViewControllerDelegate {
        let onCode: (String) -> Void,onFailure: () -> Void
        private var received = false
        init(onCode: @escaping (String) -> Void,onFailure: @escaping () -> Void) { self.onCode = onCode; self.onFailure = onFailure }
        func dataScanner(_ dataScanner: DataScannerViewController,didAdd addedItems: [RecognizedItem],allItems: [RecognizedItem]) {
            guard !received else { return }
            for item in addedItems { if case .barcode(let barcode) = item,let code = barcode.payloadStringValue,PackagedProduct.validBarcode(code) { received = true; dataScanner.stopScanning(); onCode(code); return } }
        }
        func dataScanner(_ dataScanner: DataScannerViewController,becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) { onFailure() }
    }
}
