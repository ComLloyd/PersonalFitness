import Foundation
import FitnessCore

actor NutritionLookup {
    static let shared = NutritionLookup()
    private var searches: [(query: String, date: Date, products: [NutritionFood])] = []
    private var searchTimes: [Date] = []
    private var barcodeTimes: [Date] = []
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 25
        config.httpShouldSetCookies = false
        config.urlCache = nil
        return URLSession(configuration: config)
    }()
    enum Failure: LocalizedError {
        case rate, unavailable, query
        var errorDescription: String? {
            switch self {
            case .rate: return "The lookup limit was reached. Try again in a minute or use foods saved on this phone."
            case .unavailable: return "Open Food Facts is unavailable. You can still use your library or enter a food."
            case .query: return "Enter a food name or an 8, 12, 13 or 14 digit product barcode."
            }
        }
    }

    func search(_ text: String, barcode: Bool) async throws -> [NutritionFood] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { throw Failure.query }
        let now = Date()
        let path: String
        var items = [URLQueryItem(name: "fields", value: OpenFoodData.fields)]
        if barcode {
            guard OpenFoodData.isBarcode(query) else { throw Failure.query }
            barcodeTimes.removeAll { now.timeIntervalSince($0) >= 60 }
            guard barcodeTimes.count < 15 else { throw Failure.rate }
            barcodeTimes.append(now)
            path = "/api/v3.6/product/\(query).json"
        } else {
            if let cached = searches.first(where: { $0.query == query.lowercased() && now.timeIntervalSince($0.date) < 3_600 }) {
                return cached.products
            }
            searchTimes.removeAll { now.timeIntervalSince($0) >= 60 }
            guard searchTimes.count < 10 else { throw Failure.rate }
            searchTimes.append(now)
            path = "/cgi/search.pl"
            items += [URLQueryItem(name: "search_terms", value: query), URLQueryItem(name: "search_simple", value: "1"),
                      URLQueryItem(name: "action", value: "process"), URLQueryItem(name: "json", value: "1"),
                      URLQueryItem(name: "page_size", value: "20")]
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "world.openfoodfacts.org"
        components.path = path
        components.queryItems = items
        guard let url = components.url else { throw Failure.query }
        var request = URLRequest(url: url)
        request.setValue("PersonalFitness/1.0 (+https://github.com/ComLloyd/PersonalFitness)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw Failure.unavailable }
        if http.statusCode == 429 { throw Failure.rate }
        if barcode && http.statusCode == 404 { return [] }
        guard (200..<300).contains(http.statusCode) else { throw Failure.unavailable }
        if barcode { return try OpenFoodData.decodeProduct(bytes).map { [$0] } ?? [] }
        let products = try OpenFoodData.decodeSearch(bytes)
        searches.insert((query.lowercased(), now, products), at: 0)
        searches = Array(searches.prefix(24))
        return products
    }
}
