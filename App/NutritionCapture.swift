import SwiftUI
import PhotosUI
import AVFoundation
import Vision
import VisionKit
import ImageIO
import FitnessCore

enum NutritionImageLabels {
    // Vision's general classifier includes unrelated scene labels. Restrict suggestions to
    // explicit food terms. Identity, ingredients and portions still need a user's review.
    private static let terms: Set<String> = Set("""
        apple banana pear orange grapefruit lemon lime pineapple strawberry blueberry berries grape avocado fruit
        carrot broccoli cauliflower asparagus cucumber tomato potato mushroom corn pea bean lettuce spinach vegetable salad
        rice pasta spaghetti noodle pizza bread toast bagel sandwich burger hamburger tortilla taco burrito pancake waffle
        cereal oatmeal porridge granola egg omelet omelette yogurt yoghurt cheese milk soup stew sushi seafood fish salmon
        shrimp chicken meat beef pork steak sausage tofu lentil nut peanut almond cake cookie muffin biscuit pie chocolate
        """.split(whereSeparator: \.isWhitespace).map(String.init))

    static func suggest(from data: Data) async throws -> [String] {
        try await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 1024
                  ] as CFDictionary) else { throw CocoaError(.fileReadCorruptFile) }
            let request = VNClassifyImageRequest()
            try VNImageRequestHandler(cgImage: image).perform([request])
            var seen = Set<String>()
            return Array((request.results ?? []).compactMap { result -> String? in
                guard result.confidence >= 0.15 else { return nil }
                let words = result.identifier.lowercased().split { !$0.isLetter }.map(String.init)
                guard let term = words.first(where: terms.contains), seen.insert(term).inserted else { return nil }
                return term.capitalized
            }.prefix(5))
        }.value
    }
}

struct NutritionScanner: UIViewControllerRepresentable {
    var onCode: (String) -> Void
    var onFailure: () -> Void
    func makeCoordinator() -> Delegate { Delegate(onCode: onCode, onFailure: onFailure) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean8, .ean13, .upce, .itf14])],
            qualityLevel: .balanced, recognizesMultipleItems: false, isHighlightingEnabled: true)
        controller.delegate = context.coordinator
        let delegate = context.coordinator
        DispatchQueue.main.async {
            do { try controller.startScanning() } catch { delegate.fail() }
        }
        return controller
    }
    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}
    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Delegate) {
        controller.stopScanning()
    }
    @MainActor final class Delegate: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        let onFailure: () -> Void
        var finished = false
        init(onCode: @escaping (String) -> Void, onFailure: @escaping () -> Void) {
            self.onCode = onCode
            self.onFailure = onFailure
        }
        func fail() {
            guard !finished else { return }
            finished = true
            onFailure()
        }
        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for case let .barcode(item) in addedItems {
                guard !finished, let code = item.payloadStringValue, OpenFoodData.isBarcode(code) else { continue }
                finished = true
                dataScanner.stopScanning()
                if item.observation.symbology == .upce, let expanded = OpenFoodData.expandedUPCE(code) {
                    onCode(expanded)
                } else {
                    onCode(code)
                }
            }
        }
        func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            fail()
        }
    }
}
