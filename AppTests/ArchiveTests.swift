import XCTest
@testable import PersonalFitness

final class ArchiveTests: XCTestCase {
    func testUnsupportedArchiveDoesNotReplaceData() throws {
        let archive = try Archive.encode(AppData())
        var document = try XCTUnwrap(JSONSerialization.jsonObject(with: archive) as? [String: Any])
        document["version"] = 999
        XCTAssertThrowsError(try Archive.decode(JSONSerialization.data(withJSONObject: document)))
    }

    @MainActor func testReopenAndRollbackAfterRejectedImport() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let first = try LocalDatabase(url: url)
        var model = AppData()
        model.preferences.metric = false
        try first.save(model)
        XCTAssertThrowsError(try first.restore(Data("{}".utf8)))
        XCTAssertFalse(try XCTUnwrap(LocalDatabase(url: url).load()).preferences.metric)
    }
}
