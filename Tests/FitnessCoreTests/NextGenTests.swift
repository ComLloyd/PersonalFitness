import XCTest
@testable import FitnessCore

final class NextGenTests: XCTestCase {
    func testExerciseEncyclopediaHasOver2000ValidExercises() {
        let all = TrainingLibrary.exercises
        XCTAssertGreaterThanOrEqual(all.count, 2000, "Expected 2,000+ exercises, got \(all.count)")
        XCTAssertEqual(Set(all.map(\.id)).count, all.count, "Duplicate exercise IDs found")
        for ex in all {
            XCTAssertFalse(ex.name.isEmpty)
            XCTAssertFalse(ex.instructions.isEmpty)
            let total = ex.muscles.values.reduce(0, +)
            XCTAssertEqual(total, 1.0, accuracy: 0.01, "Muscle weights for \(ex.id) must sum to 1.0")
        }
    }

    func testAllWorkoutCatalogTemplatesUseValidExerciseIDs() {
        XCTAssertGreaterThanOrEqual(WorkoutCatalog.templates.count, 290, "Expected 290+ curated workouts, got \(WorkoutCatalog.templates.count)")
        let fatLossCount = WorkoutCatalog.filter(category: .fatLoss).count
        XCTAssertGreaterThanOrEqual(fatLossCount, 60, "Expected 60+ fat loss workouts, got \(fatLossCount)")
        for template in WorkoutCatalog.templates {
            XCTAssertFalse(template.exerciseIDs.isEmpty, "Template \(template.id) has no exercises")
            for id in template.exerciseIDs {
                XCTAssertNotNil(TrainingLibrary.byID[id], "Invalid exercise ID \(id) in template \(template.id)")
            }
        }
    }

    func testWorkoutCatalogFilteringAndStartTemplate() {
        let shortBodyweight = WorkoutCatalog.filter(category: .short, duration: .under15, bodyweightOnly: true)
        XCTAssertFalse(shortBodyweight.isEmpty)
        XCTAssertTrue(shortBodyweight.allSatisfy { $0.minutes <= 15 && $0.equipment.isEmpty })

        let favID = shortBodyweight[0].id
        let favOnly = WorkoutCatalog.filter(favoritesOnly: true, favoriteIDs: [favID])
        XCTAssertEqual(favOnly.map(\.id), [favID])

        var state = TrainingState()
        XCTAssertTrue(state.startTemplate(shortBodyweight[0]))
        XCTAssertEqual(state.active?.title, shortBodyweight[0].title)
        XCTAssertFalse(state.active?.items.isEmpty ?? true)
    }

    func testPerDayScheduleIntelligenceAndUnavailableWeekdays() {
        var state = TrainingState()
        state.profile.weekdays = [2, 4, 6, 7]
        state.profile.unavailableWeekdays = [4] // Wednesday unavailable
        state.profile.maxMinutes = 40
        state.profile.dayMaxMinutes = [2: 20, 7: 55]
        state.profile.dayLocationIDs = [7: "gym"]

        let cal = Calendar(identifier: .gregorian)
        let monday = cal.date(from: DateComponents(year: 2026, month: 12, day: 7))!
        state.refreshPlan(now: monday, calendar: cal)

        let plannedWeekdays = Set(state.plan.map { cal.component(.weekday, from: $0.date) })
        XCTAssertFalse(plannedWeekdays.contains(4), "Unavailable weekday should never be scheduled")

        if let mondayPlan = state.plan.first(where: { cal.component(.weekday, from: $0.date) == 2 }) {
            XCTAssertLessThanOrEqual(mondayPlan.minutes, 20)
        }
    }

    func testVariableProgramDurationByGoalAndExperience() {
        var mobilityState = TrainingState()
        mobilityState.profile.goals = [.mobility: 3]
        XCTAssertEqual(mobilityState.programSummary().totalWeeks, 4)

        var advMuscle = TrainingState()
        advMuscle.profile.goals = [.muscle: 3]
        advMuscle.profile.experience = .advanced
        XCTAssertEqual(advMuscle.programSummary().totalWeeks, 12)
    }
}
