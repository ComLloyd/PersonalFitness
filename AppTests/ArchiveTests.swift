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

    func testArchiveRejectsInvalidNutritionRestoreAtomically() throws {
        let db = try LocalDatabase(url: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        var clean = AppData()
        clean.preferences.onboarded = true
        try db.save(clean)
        var document = try XCTUnwrap(JSONSerialization.jsonObject(with: try Archive.encode(clean)) as? [String: Any])
        var dataObj = try XCTUnwrap(document["data"] as? [String: Any])
        var nutritionObj = try XCTUnwrap(dataObj["nutrition"] as? [String: Any])
        nutritionObj["water"] = [["id": UUID().uuidString, "milliliters": -50, "date": 0]]
        dataObj["nutrition"] = nutritionObj
        document["data"] = dataObj
        let corrupt = try JSONSerialization.data(withJSONObject: document)
        XCTAssertThrowsError(try db.restore(corrupt))
        XCTAssertTrue(try XCTUnwrap(db.load()).preferences.onboarded)
    }

    func testLegacyV1ArchiveWithoutCoachHistoryDecodesCleanly() throws {
        var clean = AppData()
        clean.preferences.onboarded = true
        var document = try XCTUnwrap(JSONSerialization.jsonObject(with: try Archive.encode(clean)) as? [String: Any])
        var dataObj = try XCTUnwrap(document["data"] as? [String: Any])
        dataObj.removeValue(forKey: "coachHistory")
        document["data"] = dataObj
        let legacyBytes = try JSONSerialization.data(withJSONObject: document)
        let restored = try Archive.decode(legacyBytes)
        XCTAssertTrue(restored.preferences.onboarded)
        XCTAssertTrue(restored.coachHistory.isEmpty)
    }

    func testCoachEquipmentAndRescheduleEditsApplyDeterministically() throws {
        var model = AppData()
        model.training.profile.locationID = "gym"
        model.training.profile.weekdays = [2, 4, 6]
        model.refreshPlan(now: Date())
        let equipReply = CoachEngine.reply(.equipment, question: "I don't have my usual equipment", data: model)
        let equipEdit = try XCTUnwrap(equipReply.edit)
        XCTAssertTrue(equipEdit.apply(to: &model.training))
        XCTAssertEqual(model.training.profile.locationID, "bodyweight")

        let reschedReply = CoachEngine.reply(.reschedule, question: "Reschedule my workout to Wednesday", data: model)
        let reschedEdit = try XCTUnwrap(reschedReply.edit)
        XCTAssertTrue(reschedEdit.apply(to: &model.training))
        XCTAssertEqual(model.training.profile.weekdays.count, 3)

        let goalReply = CoachEngine.reply(.goal, question: "I want to focus on strength", data: model)
        let goalEdit = try XCTUnwrap(goalReply.edit)
        XCTAssertTrue(goalEdit.apply(to: &model.training))
        XCTAssertEqual(model.training.profile.goals[.strength], 3)

        let nutritionReply = CoachEngine.reply(.fuel, question: "How many calories did I eat today?", data: model)
        XCTAssertFalse(nutritionReply.text.isEmpty)
    }

    func testLegacyPreferencesWithoutAudioCoachDecodesDefaults() throws {
        var clean = AppData()
        clean.preferences.onboarded = true
        var doc = try XCTUnwrap(JSONSerialization.jsonObject(with: try Archive.encode(clean)) as? [String: Any])
        var dataObj = try XCTUnwrap(doc["data"] as? [String: Any])
        var prefsObj = try XCTUnwrap(dataObj["preferences"] as? [String: Any])
        prefsObj.removeValue(forKey: "audioCoach")
        dataObj["preferences"] = prefsObj
        doc["data"] = dataObj
        let restored = try Archive.decode(try JSONSerialization.data(withJSONObject: doc))
        XCTAssertTrue(restored.preferences.audioCoach.enabled)
        XCTAssertEqual(restored.preferences.audioCoach.frequency, .standard)
        XCTAssertFalse(restored.preferences.audioCoach.motionRepAssist)
    }

    func testWorkoutPresentationCarriesLiveActivityRestUntil() throws {
        var model = AppData()
        XCTAssertTrue(model.training.startManual(ids: ["squat"], now: Date()))
        let restTarget = Date().addingTimeInterval(45)
        model.training.active?.restUntil = restTarget
        let pres = WorkoutPresentation(model)
        XCTAssertEqual(pres.id, model.training.active?.id)
        XCTAssertEqual(pres.state.restUntil, restTarget)
    }

    func testOnboardingInterpreterExtractsGoalsEquipmentDurationAndRestrictions() {
        let parsed = OnboardingInterpreter.parse("I want to build strength and run a 5K, 4 days a week, 35 min with dumbbells at home, protect my knees")
        XCTAssertEqual(parsed.goals[.strength], 3)
        XCTAssertEqual(parsed.goals[.running], 3)
        XCTAssertEqual(parsed.locationID, "limited")
        XCTAssertEqual(parsed.maxMinutes, 35)
        XCTAssertEqual(parsed.daysPerWeek, 4)
        XCTAssertTrue(parsed.restrictions.contains(.squat))
        XCTAssertTrue(parsed.restrictions.contains(.lunge))
    }

    func testSuperchargedCoachCanBuildInstantWorkoutChangeScheduleAndLogCheckIn() throws {
        var model = AppData()
        model.training.profile.weekdays = [2, 4, 6]
        model.refreshPlan(now: Date())

        let instant = CoachEngine.reply(.instantWorkout, question: "Give me a 20 min upper body workout right now", data: model)
        let instantEdit = try XCTUnwrap(instant.edit)
        XCTAssertTrue(instantEdit.launchesWorkout)
        XCTAssertTrue(instantEdit.apply(to: &model))
        XCTAssertNotNil(model.training.active)

        let daysReply = CoachEngine.reply(.scheduleDays, question: "Switch me to 5 days a week", data: model)
        let daysEdit = try XCTUnwrap(daysReply.edit)
        XCTAssertTrue(daysEdit.apply(to: &model))
        XCTAssertEqual(model.training.profile.weekdays.count, 5)

        let checkReply = CoachEngine.reply(.checkinLog, question: "I slept 5 hours and feel tired", data: model)
        let checkEdit = try XCTUnwrap(checkReply.edit)
        XCTAssertTrue(checkEdit.apply(to: &model))
        XCTAssertEqual(model.activity.health(on: Date()).sleepHours, 5.0)
    }
}
