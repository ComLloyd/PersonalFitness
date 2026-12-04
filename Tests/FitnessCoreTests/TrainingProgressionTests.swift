import XCTest
@testable import FitnessCore

final class TrainingProgressionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }

    private func benchHistory(effort: Int, sessionCount: Int = 1) -> TrainingState {
        var state = TrainingState()
        state.profile.experience = .intermediate
        state.profile.locationID = "gym"
        for day in 1...sessionCount {
            let date = now.addingTimeInterval(Double(-day * 3 * 86400))
            let sets = (1...3).map { i in
                TrainingSet(exerciseID: "bench-press", reps: 12, kg: 20, effort: effort, completedAt: date.addingTimeInterval(Double(i * 100)))
            }
            state.history.append(TrainingSession(title: "Upper", startedAt: date, durationSeconds: 900, sets: sets))
        }
        return state
    }

    func testHighRepComfortableSetsProgressLoadGradually() {
        var state = benchHistory(effort: 6)
        XCTAssertTrue(state.startManual(ids: ["bench-press"], now: now))
        XCTAssertEqual(state.active?.items.first?.kg, 20.5)
        XCTAssertEqual(state.active?.items.first?.reps, 10)
    }

    func testRepeatedHardPlateauBacksOffWorkingWeight() {
        var state = benchHistory(effort: 8, sessionCount: 3)
        XCTAssertTrue(state.startManual(ids: ["bench-press"], now: now))
        XCTAssertEqual(state.active?.items.first?.kg, 18)
        XCTAssertEqual(state.active?.items.first?.reps, 11)
        XCTAssertEqual(state.active?.items.first?.sets, 2)
    }

    func testDuplicateConfirmationAndInvalidInputsDoNotAddSets() {
        var state = TrainingState()
        XCTAssertTrue(state.startManual(ids: ["squat"], now: now))
        XCTAssertFalse(state.log(exerciseID: "squat", reps: 0, kg: 0, seconds: 0, meters: 0, effort: 5, now: now))
        XCTAssertFalse(state.log(exerciseID: "squat", reps: 8, kg: 10, seconds: 0, meters: 0, effort: 5, now: now))
        for expected in [true, false] {
            XCTAssertEqual(state.log(exerciseID: "squat", reps: 8, kg: 0, seconds: 0, meters: 0, effort: 5,
                                     expectedCount: 0, now: now), expected)
        }
        XCTAssertEqual(state.active?.completedCount, 1)
        XCTAssertFalse(state.substituteActive("squat", with: "wall-sit", now: now))
    }

    func testMissedSessionIsDroppedAndNeverDoubledUp() {
        var state = TrainingState()
        state.profile.weekdays = [calendar.component(.weekday, from: now)]
        state.refreshPlan(now: now, calendar: calendar)
        let missed = state.plan[0].date
        let nextDay = calendar.date(byAdding: .day, value: 1, to: now)!
        state.refreshPlan(now: nextDay, calendar: calendar)
        XCTAssertEqual(state.plan.count, 1)
        XCTAssertEqual(calendar.dateComponents([.day], from: missed, to: state.plan[0].date).day, 7)
        XCTAssertTrue(state.history.isEmpty)
    }

    func testPlanSwapPersistsAcrossRelaunchAndRevalidatesRestrictions() throws {
        var state = TrainingState()
        state.profile.goals = [.strength: 3]
        state.profile.weekdays = [calendar.component(.weekday, from: now)]
        state.profile.preferred = ["wall-push"]
        state.refreshPlan(now: now, calendar: calendar)
        let day = state.plan[0].date
        XCTAssertTrue(state.substitute(planDate: day, exerciseID: "wall-push", with: "knee-push"))
        var restored = try JSONDecoder().decode(TrainingState.self, from: JSONEncoder().encode(state))
        restored.refreshPlan(now: now, calendar: calendar)
        XCTAssertTrue(restored.plan[0].items.contains { $0.exerciseID == "knee-push" })
        restored.profile.excluded.insert("knee-push")
        restored.refreshPlan(now: now, calendar: calendar)
        XCTAssertFalse(restored.plan[0].items.contains { $0.exerciseID == "knee-push" })
    }

    func testEnduranceTimeReflectsComfortableWalkAndRecentEffort() {
        var state = TrainingState()
        state.profile.comfortableWalkMinutes = 8
        state.profile.preferred = ["walk"]
        state.profile.goals = [.walking: 3]
        state.profile.weekdays = [calendar.component(.weekday, from: now)]
        state.refreshPlan(now: now, calendar: calendar)
        XCTAssertEqual(state.plan[0].items.first?.seconds, 480)
        state.history.append(TrainingSession(title: "Walk", startedAt: now.addingTimeInterval(-3 * 86400),
            durationSeconds: 300, sets: [TrainingSet(exerciseID: "walk", seconds: 300, meters: 400, effort: 8)]))
        state.refreshPlan(now: now, calendar: calendar)
        XCTAssertEqual(state.plan[0].items.first?.seconds, 255)
    }

    func testInvalidRestoreCannotOverflowPlannerOrBreakExerciseReferences() {
        var state = TrainingState()
        XCTAssertTrue(state.isValidForRestore)
        state.profile.maxMinutes = Int.max
        XCTAssertFalse(state.isValidForRestore)
        state.profile.maxMinutes = 30
        state.history.append(TrainingSession(title: "Broken", startedAt: now, durationSeconds: 60,
                                            sets: [TrainingSet(exerciseID: "missing", reps: 5)]))
        XCTAssertFalse(state.isValidForRestore)
    }
}
