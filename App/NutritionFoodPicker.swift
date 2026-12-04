import SwiftUI
import AVFoundation
import PhotosUI
import VisionKit
import FitnessCore

struct NutritionFoodPicker: View {
    @EnvironmentObject private var store: AppStore
    let date: Date
    let purpose: NutritionEditorPurpose
    let commit: NutritionFoodCommit
    @State private var query = ""
    @State private var remote: [NutritionFood] = []
    @State private var photo: PhotosPickerItem?
    @State private var labels: [String] = []
    @State private var photoMessage = ""
    @State private var readingPhoto = false
    @State private var message = ""
    @State private var searching = false
    @State private var cachedCode: String?
    @State private var scanning = false
    @State private var requestTask: Task<Void, Never>?

    var body: some View {
        List {
            Section {
                NavigationLink {
                    editor(for: NutritionFood(name: query))
                } label: { Label("Enter a food", systemImage: "square.and.pencil") }
                PhotosPicker(selection: $photo, matching: .images) {
                    Label("Identify food in a photo", systemImage: "photo")
                }
                Button {
                    Task { await openCamera() }
                } label: { Label("Scan a product barcode", systemImage: "barcode.viewfinder") }
            }
            if readingPhoto || !labels.isEmpty || !photoMessage.isEmpty {
                Section("Photo suggestions") {
                    if readingPhoto { ProgressView("Identifying foods on this phone") }
                    ForEach(labels, id: \.self) { label in
                        NavigationLink(label) { editor(for: NutritionFood(name: label)) }
                    }
                    if !photoMessage.isEmpty { Text(photoMessage).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            Section {
                TextField("Food name or barcode", text: $query)
                    .submitLabel(.search)
                    .onSubmit { lookup(query) }
                    .onChange(of: query) { _, _ in
                        requestTask?.cancel()
                        searching = false
                        remote = []
                        message = ""
                        cachedCode = nil
                    }
                Button { lookup(query) } label: {
                    Label("Search Open Food Facts", systemImage: "magnifyingglass")
                }.disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || searching)
                if searching { ProgressView("Looking up food") }
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.secondary) }
                if let code = cachedCode {
                    Button("Refresh product details") { lookup(code, refresh: true) }.disabled(searching)
                }
                ForEach(remote) { row($0) }
            } header: { Text("Product lookup") } footer: {
                Text("Online lookup sends the search words or scanned barcode to Open Food Facts. Photos are processed on this phone.")
            }
            let remoteIDs = Set(remote.map(\.id))
            let local = store.data.nutrition.localFoods(matching: query).filter { !remoteIDs.contains($0.id) }
            if !local.isEmpty {
                Section("On this phone") { ForEach(local.prefix(40)) { row($0) } }
            }
            Section {
                Link("Product data · Open Food Facts contributors", destination: URL(string: "https://world.openfoodfacts.org/data")!)
                Link("Open Database License", destination: URL(string: "https://opendatacommons.org/licenses/odbl/1-0/")!)
            }.font(.footnote)
        }
        .navigationTitle(purpose == .ingredient ? "Choose ingredient" : "Choose food")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $scanning) {
            NavigationStack {
                NutritionScanner { code in
                    scanning = false
                    lookup(code)
                } onFailure: {
                    scanning = false
                    message = "The camera is unavailable. Enter the barcode in Product lookup."
                }.navigationTitle("Scan barcode").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { scanning = false } } }
            }
        }
        .task(id: photo) {
            guard let selected = photo else { return }
            labels = []
            photoMessage = ""
            readingPhoto = true
            do {
                guard let bytes = try await selected.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadUnknown) }
                let suggestions = try await NutritionImageLabels.suggest(from: bytes)
                try Task.checkCancellation()
                labels = suggestions
                photoMessage = suggestions.isEmpty ? "No food was identified. Use Enter a food to describe the meal."
                    : "Choose an identity, then review ingredients and portion size. Use Enter a food for another item."
            } catch {
                guard !Task.isCancelled else { return }
                photoMessage = "This photo could not be read. Choose another image or enter the food."
            }
            readingPhoto = false
        }
        .onDisappear { requestTask?.cancel() }
    }

    private func row(_ food: NutritionFood) -> some View {
        NavigationLink {
            editor(for: food)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(food.name)
                if let brand = food.brand, !brand.isEmpty { Text(brand).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }

    private func editor(for food: NutritionFood) -> some View {
        NutritionFoodEditor(food: food, date: date, purpose: purpose, commit: commit)
    }

    private func lookup(_ input: String, refresh: Bool = false) {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        requestTask?.cancel()
        let barcode = OpenFoodData.isBarcode(value)
        let existing = barcode ? store.data.nutrition.cachedBarcode(value) : nil
        cachedCode = nil
        if !refresh, let existing {
            cachedCode = value
            remote = [existing]
            message = "Saved product details. Check the package for changes."
            searching = false
            return
        }
        remote = []
        searching = true
        message = ""
        requestTask = Task { @MainActor in
            do {
                let foods = try await NutritionLookup.shared.search(value, barcode: barcode)
                try Task.checkCancellation()
                remote = foods
                if foods.isEmpty { message = "No matching product. Try another name or enter the label." }
                else if !store.update({ $0.nutrition.cache(foods) }) { message = "Results are available now. The offline copy could not be saved." }
            } catch {
                guard !Task.isCancelled else { return }
                if let existing {
                    remote = [existing]
                    cachedCode = value
                    message = "Showing the saved copy. " + error.localizedDescription
                } else {
                    message = error.localizedDescription
                }
            }
            searching = false
        }
    }

    @MainActor private func openCamera() async {
        guard DataScannerViewController.isSupported else {
            message = "Barcode scanning is unavailable on this device. Enter the product number."
            return
        }
        let permission = AVCaptureDevice.authorizationStatus(for: .video)
        let allowed: Bool
        if permission == .notDetermined { allowed = await AVCaptureDevice.requestAccess(for: .video) }
        else { allowed = permission == .authorized }
        guard allowed, DataScannerViewController.isAvailable else {
            message = "Camera access is unavailable. Enter a barcode or allow camera access in Settings."
            return
        }
        scanning = true
    }
}
