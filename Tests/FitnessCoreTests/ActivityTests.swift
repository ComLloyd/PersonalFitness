import Foundation
import XCTest
@testable import FitnessCore

final class ActivityTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }
    private func day(_ number: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 2, day: number))! }
    private func exercise() -> TrainingExercise {
        .init(id: "test-press", name: "Test press", movement: .push, primaryMuscles: ["chest"], muscles: ["chest": 0.7, "triceps": 0.3], instructions: "", mistake: "", tracking: .loadReps)
    }

    func testReadinessNeedsEvidenceAndPersonalBaseline() {
        var state = ActivityState()
        let training = TrainingState()
        XCTAssertNil(state.readiness(on: day(10), training: training, calendar: calendar).score)
        for i in 1...6 {
            var sample = HealthDay(day(i)); sample.sleepHours = 8
            state.saveHealth(sample, calendar: calendar)
        }
        var today = HealthDay(day(10)); today.sleepHours = 6
        state.saveHealth(today, calendar: calendar)
        let under = state.readiness(on: day(10), training: training, calendar: calendar)
        XCTAssertEqual(under.score, 50)
        today.sleepHours = 8
        state.saveHealth(today, calendar: calendar)
        XCTAssertEqual(state.readiness(on: day(10), training: training, calendar: calendar).score, 75)
        XCTAssertEqual(state.trainingContext(on: day(10), training: training, calendar: calendar).baselineSleepHours, 8)
    }

    func testRestPreservesAndMissedDayBreaksStreak() {
        var activity = ActivityState()
        for d in [1,3,5] { activity.insert(.init(kind: .walk, start: day(d), duration: 600)) }
        activity.recoveryDays = [day(2)]
        let index = ActivityIndex(training: TrainingState(), activity: activity, calendar: calendar)
        XCTAssertEqual(index.streak(asOf: day(3), recoveryDays: activity.recoveryDays).current, 2)
        XCTAssertEqual(index.streak(asOf: day(5), recoveryDays: activity.recoveryDays).current, 1)
        XCTAssertEqual(index.streak(asOf: day(5), recoveryDays: activity.recoveryDays).longest, 2)
    }

    func testSourcePrecedenceAndManualRemoval() {
        var activity = ActivityState()
        var direct = HealthDay(day(1), source: .healthKit); direct.steps = 1000; direct.restingPulse = 55
        var manual = HealthDay(day(1)); manual.steps = 900
        activity.saveHealth(direct, calendar: calendar); activity.saveHealth(manual, calendar: calendar)
        XCTAssertEqual(activity.health(on: day(1), calendar: calendar).steps, 900)
        XCTAssertEqual(activity.health(on: day(1), calendar: calendar).restingPulse, 55)
        activity.saveHealth(HealthDay(day(1)), calendar: calendar)
        XCTAssertEqual(activity.health(on: day(1), calendar: calendar).steps, 1000)
    }

    func testImportKeepsManualWorkAndAvoidsDuplicateSessions() {
        var state = ActivityState()
        state.insert(.init(kind: .walk, start: day(1), duration: 1800, effort: 5))
        let watch = ActivityRecord(kind: .walk, start: day(1).addingTimeInterval(10), duration: 1805, meters: 2300, source: .healthKit, externalID: "watch")
        XCTAssertFalse(state.insert(watch))
        XCTAssertEqual(state.records.count, 1)
        XCTAssertEqual(state.records.first?.effort, 5)
        XCTAssertEqual(state.records.first?.meters, 2300)
        let lifting = ActivityRecord(kind: .other, start: day(2), duration: 2000, source: .export)
        XCTAssertFalse(state.insert(lifting, confirmedSessions: [(day(2), 2000)]))
    }

    func testSessionRecordsAndMuscleSharesOnlyUseConfirmedSets() throws {
        var training = TrainingState()
        let ex = exercise()
        training.customExercises.append(ex)
        for i in [1,2] {
            training.history.append(.init(title: "Test", startedAt: day(i), durationSeconds: 600, sets: [
                .init(exerciseID: ex.id, reps: 5, kg: Double(20*i), effort: 6, completedAt: day(i))
            ]))
        }
        let index = ActivityIndex(training: training, activity: ActivityState(), calendar: calendar)
        XCTAssertEqual(index.records.count, 1)
        XCTAssertEqual(index.day(day(2)).volumeKG, 200)
        XCTAssertEqual(index.day(day(2)).load, 60)
        let muscles = BodyAnalytics.analyze(training, asOf: day(2), calendar: calendar)
        let chest = try XCTUnwrap(muscles["chest"]), triceps = try XCTUnwrap(muscles["triceps"])
        XCTAssertEqual(chest.direct, 1.4, accuracy: 0.001)
        XCTAssertEqual(chest.indirect, 0)
        XCTAssertEqual(triceps.indirect, 0.6, accuracy: 0.001)
        XCTAssertEqual(chest.progression ?? 0, 100, accuracy: 0.001)
        XCTAssertEqual(chest.trainingDays, 2)
        let rested = BodyAnalytics.analyze(training, asOf: day(10), calendar: calendar)
        XCTAssertGreaterThan(rested["chest"]!.recoveryPercent!, chest.recoveryPercent!)
    }

    func testRouteCalculatesInterpolatedKilometerAndElevation() {
        let a = RouteFix(latitude: 0, longitude: 0, altitude: 10, time: day(1))
        let b = RouteFix(latitude: 0, longitude: 0.018, altitude: 20, time: day(1).addingTimeInterval(600))
        let route = RouteSummary([a,b])
        XCTAssertEqual(route.meters, 2001.5, accuracy: 2)
        XCTAssertEqual(route.kilometerSeconds.count, 2)
        XCTAssertEqual(route.kilometerSeconds[0], 300, accuracy: 1)
        XCTAssertEqual(route.ascent, 10)
    }

    func testXMLUnionsOverlappingSleepAndReimportIsIdempotent() throws {
        let xml = """
        <HealthData>
        <Record type="HKQuantityTypeIdentifierStepCount" sourceName="Watch" unit="count" endDate="2026-02-01 12:00:00 +0000" value="1000" />
        <Record type="HKQuantityTypeIdentifierStepCount" sourceName="iPhone" unit="count" endDate="2026-02-01 12:00:00 +0000" value="800" />
        <Record type="HKCategoryTypeIdentifierSleepAnalysis" value="HKCategoryValueSleepAnalysisAsleepCore" startDate="2026-01-31 22:00:00 +0000" endDate="2026-02-01 06:00:00 +0000" />
        <Record type="HKCategoryTypeIdentifierSleepAnalysis" value="HKCategoryValueSleepAnalysisAsleepDeep" startDate="2026-02-01 02:00:00 +0000" endDate="2026-02-01 04:00:00 +0000" />
        <Record type="HKQuantityTypeIdentifierHeartRate" unit="count/min" startDate="2026-02-01 12:08:00 +0000" endDate="2026-02-01 12:08:00 +0000" value="151" />
        <Record type="HKQuantityTypeIdentifierHeartRate" unit="count/min" startDate="2026-02-01 19:08:00 +0000" endDate="2026-02-01 19:08:00 +0000" value="72" />
        <Workout workoutActivityType="HKWorkoutActivityTypeRunning" startDate="2026-02-01 12:00:00 +0000" endDate="2026-02-01 12:30:00 +0000" duration="30" durationUnit="min">
          <WorkoutStatistics type="HKQuantityTypeIdentifierDistanceWalkingRunning" sum="5" unit="km" />
        </Workout></HealthData>
        """
        let incoming = try ActivityHealthXML.read(data: Data(xml.utf8), calendar: calendar, asOf: day(2))
        var activity = ActivityState()
        XCTAssertEqual(incoming.apply(to: &activity, training: TrainingState(), calendar: calendar), 1)
        XCTAssertEqual(incoming.apply(to: &activity, training: TrainingState(), calendar: calendar), 0)
        XCTAssertEqual(activity.records.first?.meters, 5000)
        XCTAssertEqual(activity.records.first?.duration, 1800)
        XCTAssertEqual(activity.records.first?.heart.map(\.bpm), [151])
        XCTAssertEqual(activity.days.first?.meanPulse, 111.5)
        XCTAssertEqual(activity.days.count, 1)
        XCTAssertEqual(activity.days.first?.sleepHours, 8)
        XCTAssertEqual(activity.days.first?.steps, 1000)
        XCTAssertThrowsError(try ActivityHealthXML.read(data: Data("<Else/>".utf8)))
    }

    func testLaterLocalRouteWinsMetadataAndPreservesImportedPulse() {
        var state = ActivityState()
        let imported = ActivityRecord(kind: .walk, start: day(3), duration: 600, source: .healthKit, externalID: "abc",
                                      heart: [.init(time: day(3), bpm: 90)])
        state.insert(imported)
        let start = RouteFix(latitude: 40, longitude: 10, altitude: nil, time: day(3))
        state.insert(.init(kind: .walk, name: "Walk home", start: day(3), duration: 604, meters: 740, effort: 3, source: .gps, route: [start]))
        XCTAssertEqual(state.records.count, 1)
        XCTAssertEqual(state.records.first?.name, "Walk home")
        XCTAssertEqual(state.records.first?.heart.first?.bpm, 90)
        XCTAssertEqual(state.records.first?.route.count, 1)
        XCTAssertEqual(state.records.first?.id, imported.id)
    }

    func testZonesRequireExplicitBoundariesAndMeasuredSamples() {
        var state = ActivityState()
        let record = ActivityRecord(kind: .cycle, start: day(1), duration: 1000, heart: [
            .init(time: day(1), bpm: 110), .init(time: day(1), bpm: 120), .init(time: day(1), bpm: 170)
        ])
        XCTAssertNil(state.zoneCounts(for: record))
        state.zoneBoundaries = [120,140,160,180]
        XCTAssertEqual(state.zoneCounts(for: record), [1,1,0,1,0])
    }

    func testTrainingContextClipsActivityToLast24Hours() {
        var state = ActivityState()
        state.insert(.init(kind: .cycle, start: day(2).addingTimeInterval(-1800), duration: 3600))
        state.insert(.init(kind: .walk, start: day(4), duration: 600))
        let context = state.trainingContext(on: day(3), training: TrainingState(), calendar: calendar)
        XCTAssertEqual(context.activityMinutesLast24h, 30)
    }
}
