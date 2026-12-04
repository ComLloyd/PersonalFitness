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
    func testRestorePreservesPreviousJournalAndRejectsDamagedFile() throws {
        let db = try LocalDatabase(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        var before = AppData()
        before.preferences.showLevels = true
        try db.save(before)
        var incoming = AppData()
        incoming.preferences.showLevels = false
        try db.restore(Archive.encode(incoming))
        XCTAssertFalse(try XCTUnwrap(db.load()).preferences.showLevels)
        XCTAssertTrue(try XCTUnwrap(db.load(rollback: true)).preferences.showLevels)
        XCTAssertThrowsError(try db.restore(Data([0, 1, 2])))
        XCTAssertFalse(try XCTUnwrap(db.load()).preferences.showLevels)
    }

    func testCoachProposalLeavesHistoryUnchangedUntilConfirmed() throws {
        var model = AppData()
        model.training.profile.weekdays = Set(1...7)
        model.refreshPlan(now: Date())
        let original = try XCTUnwrap(model.training.plan.first)
        let proposal = CoachEngine.reply(.shorten, question: "Shorten it to 5 minutes", data: model)
        XCTAssertEqual(model.training.plan.first?.minutes, original.minutes)
        let edit = try XCTUnwrap(proposal.edit)
        XCTAssertTrue(edit.apply(to: &model.training))
        XCTAssertLessThanOrEqual(try XCTUnwrap(model.training.plan.first?.minutes), 5)
        XCTAssertTrue(model.training.history.isEmpty)
    }
}
