import XCTest
@testable import FitnessCore

final class TrainingTests: XCTestCase {
    var today: Date { Date(timeIntervalSince1970: 1_700_000_000) }
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }

    func testPlannerRespectsMovementEquipmentAndAvailability() {
        var s = TrainingState()
        s.profile.weekdays = [2, 4]
        s.profile.restricted = [.squat, .push]
        s.refreshPlan(now: today, calendar: cal)
        XCTAssertEqual(s.plan.count, 2)
        for day in s.plan {
            XCTAssertTrue([2, 4].contains(cal.component(.weekday, from: day.date)))
            XCTAssertFalse(day.items.isEmpty)
            for item in day.items {
                let e = s.exercise(id: item.exerciseID)!
                XCTAssertTrue(e.equipment.isEmpty)
                XCTAssertFalse(s.profile.restricted.contains(e.movement))
            }
        }
    }

    func testLowReadinessReducesImmediateTraining() {
        var s = TrainingState()
        s.profile.weekdays = [cal.component(.weekday, from: today)]
        s.refreshPlan(now: today, calendar: cal)
        let usual = s.plan.first!.minutes
        s.refreshPlan(now: today, calendar: cal, context: TrainingContext(readiness: 0.15))
        XCTAssertLessThan(s.plan.first!.minutes, usual)
    }

    func testPartialWorkoutSurvivesRelaunchAndFinishesOnce() throws {
        var s = TrainingState()
        XCTAssertTrue(s.startManual(ids: ["squat", "bridge"], now: today))
        XCTAssertFalse(s.finish(now: today))
        XCTAssertTrue(s.log(exerciseID: "squat", reps: 8, kg: 0, seconds: 0, meters: 0, effort: 6, now: today))
        s.togglePause(now: today.addingTimeInterval(60))
        var loaded = try JSONDecoder().decode(TrainingState.self, from: JSONEncoder().encode(s))
        XCTAssertFalse(loaded.log(exerciseID: "bridge", reps: 8, kg: 0, seconds: 0, meters: 0, effort: 6, now: today))
        loaded.togglePause(now: today.addingTimeInterval(180))
        XCTAssertTrue(loaded.finish(now: today.addingTimeInterval(240)))
        XCTAssertEqual(loaded.history.first?.durationSeconds, 120)
        XCTAssertEqual(loaded.history.first?.sets.map(\.exerciseID), ["squat"])
        XCTAssertFalse(loaded.finish(now: today))
    }

    func testCatalogWeightsAndStableIDs() {
        let es = TrainingState().exercises
        XCTAssertEqual(Set(es.map(\.id)).count, es.count)
        for e in es {
            XCTAssertEqual(e.muscles.values.reduce(0,+), 1, accuracy: 0.00001, e.id)
            XCTAssertFalse(e.instructions.isEmpty)
            XCTAssertTrue(e.primaryMuscles.isSubset(of: Set(e.muscles.keys)))
        }
    }

    func testShorteningSurvivesRefreshAndInvalidAlternativesAreRejected() {
        var s = TrainingState()
        s.refreshPlan(now: today, calendar: cal)
        let date = s.plan.first!.date
        XCTAssertTrue(s.shortenNextSession(to: 10, now: today, calendar: cal))
        s.refreshPlan(now: today, calendar: cal)
        XCTAssertLessThanOrEqual(s.plan.first!.minutes, 10)
        XCTAssertFalse(s.substitute(planDate: date, exerciseID: s.plan.first!.items.first!.exerciseID, with: "nonexistent"))
    }

    func testRollingConsistencyIntensityRescheduleLocationAndSkip() {
        var s = TrainingState()
        s.profile.locationID = "gym"
        s.profile.weekdays = [2, 4, 6]
        s.refreshPlan(now: today, calendar: cal)
        XCTAssertEqual(s.programSummary(now: today, calendar: cal).daysPerWeek, 3)
        XCTAssertTrue([TrainingIntensity.low, .moderate, .high].contains(s.estimatedIntensity(for: s.plan.first!)))

        // Empty journal has 0 rolling consistency even with recovery days
        let emptyIndex = ActivityIndex(training: s, activity: ActivityState(), calendar: cal)
        let recovery = Set((0..<7).compactMap { cal.date(byAdding: .day, value: -$0, to: cal.startOfDay(for: today)) })
        XCTAssertEqual(emptyIndex.rollingConsistency(asOf: today, recoveryDays: recovery).consistentDays, 0)

        // Switching location to bodyweight updates plan cleanly
        XCTAssertTrue(s.switchLocation(id: "bodyweight", now: today, calendar: cal))
        XCTAssertEqual(s.profile.locationID, "bodyweight")
        XCTAssertTrue(s.plan.allSatisfy { day in day.items.allSatisfy { s.exercise(id: $0.exerciseID)?.equipment.isEmpty == true } })

        // Rescheduling moves the next session without doubling up
        XCTAssertTrue(s.rescheduleNextSession(toWeekday: 3, now: today, calendar: cal))
        XCTAssertTrue(s.profile.weekdays.contains(3))
        XCTAssertEqual(s.profile.weekdays.count, 3)

        // Skipping an unlogged exercise preserves the remaining workout
        XCTAssertTrue(s.startManual(ids: ["squat", "bridge"], now: today))
        XCTAssertTrue(s.skipActiveExercise("bridge"))
        XCTAssertEqual(s.active?.items.map(\.exerciseID), ["squat"])
        XCTAssertFalse(s.skipActiveExercise("squat"))

        // Logged workout + recovery days fill rolling 7-day consistency
        XCTAssertTrue(s.log(exerciseID: "squat", reps: 10, kg: 0, seconds: 0, meters: 0, effort: 7, now: today))
        XCTAssertTrue(s.finish(now: today.addingTimeInterval(600), calendar: cal))
        let filledIndex = ActivityIndex(training: s, activity: ActivityState(), calendar: cal)
        let window = filledIndex.rollingConsistency(asOf: today, recoveryDays: recovery)
        XCTAssertTrue(window.todayConsistent)
        XCTAssertEqual(window.consistentDays, 7)
        XCTAssertEqual(window.progress, 1.0, accuracy: 0.001)
    }
}
