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

    func testConsecutiveSplitDaysAreRealStrengthWorkoutsNotMobility() {
        var state = TrainingState()
        state.profile.locationID = "gym"
        state.profile.experience = .intermediate
        state.profile.goals = [.muscle: 3]
        state.profile.split = .upperLower
        state.profile.weekdays = [2, 3, 5, 6] // Mon, Tue, Thu, Fri

        let cal = Calendar(identifier: .gregorian)
        let monday = cal.date(from: DateComponents(year: 2026, month: 12, day: 7))!
        state.refreshPlan(now: monday, calendar: cal)

        XCTAssertEqual(state.plan.count, 4)
        for day in state.plan {
            XCTAssertFalse(day.title.contains("Light Recovery"), "Upper/Lower back-to-back days should not be wiped to Light Recovery: \(day.title)")
            let strengthItems = day.items.compactMap { state.exercise(id: $0.exerciseID) }.filter { $0.movement.isStrength }
            XCTAssertGreaterThanOrEqual(strengthItems.count, 3, "Every Upper/Lower day should have at least 3 real strength exercises")
        }
    }

    func testSmartStartingWeightsAndTemplateSpecificPrescriptions() {
        var state = TrainingState()
        state.profile.locationID = "gym"
        state.profile.experience = .intermediate

        // Barbell 5x5 template should prescribe 5 sets x 5 reps with non-zero starting barbell weights
        let fiveByFive = WorkoutCatalog.templates.first { $0.id == "barbell-5x5-foundation" }!
        let preview = state.previewPrescriptions(for: fiveByFive)
        let squat = preview.first { $0.exerciseID == "bar-squat" }!
        XCTAssertEqual(squat.sets, 5)
        XCTAssertEqual(squat.reps, 5)
        XCTAssertEqual(squat.rest, 150)
        XCTAssertGreaterThanOrEqual(squat.kg, 40)

        // Volume calculation
        XCTAssertTrue(state.startTemplate(fiveByFive))
        XCTAssertTrue(state.log(exerciseID: "bar-squat", reps: 5, kg: 60, seconds: 0, meters: 0, effort: 7))
        XCTAssertEqual(state.active?.totalVolumeKg ?? 0, 300, accuracy: 0.01)

        // Bodyweight rep exercises on strength goal should prescribe realistic rep counts (>= 10), not 5 reps
        let pushup = state.exercise(id: "pushup")!
        let pushupRx = state.prescription(for: pushup, goal: .strength, easy: false, minutes: 35, now: Date())
        XCTAssertGreaterThanOrEqual(pushupRx.reps, 10)
        XCTAssertEqual(pushupRx.rest, 60)

        // Saved Routines + Epley 1RM
        let routine = state.saveRoutine(title: "My Heavy Push", exerciseIDs: ["bar-bench", "db-overhead", "pressdown"])
        XCTAssertNotNil(routine)
        XCTAssertEqual(state.savedRoutines.count, 1)
        XCTAssertTrue(state.startRoutine(routine!, forceReplaceActive: true))
        XCTAssertEqual(state.active?.title, "My Heavy Push")
        XCTAssertTrue(state.log(exerciseID: "bar-bench", reps: 6, kg: 80, seconds: 0, meters: 0, effort: 8))
        XCTAssertTrue(state.finish())
        let orm = state.estimatedOneRepMaxKg(for: "bar-bench") ?? 0
        XCTAssertEqual(orm, 96.0, accuracy: 0.1) // 80 * (1 + 6/30) = 96

        // Freestyle Empty Workout + Exercise Reordering + Remove Unlogged Set
        XCTAssertTrue(state.startEmptyWorkout(title: "Freestyle Gym", forceReplaceActive: true))
        XCTAssertEqual(state.active?.title, "Freestyle Gym")
        XCTAssertEqual(state.active?.items.count, 0)
        state.active?.items.append(TrainingPrescription(exerciseID: "bar-bench", sets: 3, reps: 8, kg: 60, seconds: 0, rest: 90))
        state.active?.items.append(TrainingPrescription(exerciseID: "barbell-row", sets: 3, reps: 8, kg: 60, seconds: 0, rest: 90))
        XCTAssertTrue(state.moveActiveExercise(from: 0, to: 1))
        XCTAssertEqual(state.active?.items.map(\.exerciseID), ["barbell-row", "bar-bench"])
        XCTAssertTrue(state.removeUnloggedSet(for: "barbell-row"))
        XCTAssertEqual(state.active?.items[0].sets, 2)

        // Body measurements + 30d delta + PR wall + Share summary
        var activity = ActivityState()
        let now = Date()
        XCTAssertTrue(activity.logBodyMeasurement(BodyMeasurementEntry(date: now.addingTimeInterval(-14 * 86400), weightKg: 82.0, bodyFatPercent: 18.0)))
        XCTAssertTrue(activity.logBodyMeasurement(BodyMeasurementEntry(date: now, weightKg: 80.5, bodyFatPercent: 17.2)))
        XCTAssertEqual(activity.latestBodyWeightKg ?? 0, 80.5, accuracy: 0.01)
        XCTAssertEqual(activity.bodyWeightDeltaKg(days: 30, asOf: now) ?? 0, -1.5, accuracy: 0.01)

        let prs = state.personalRecordsWall()
        XCTAssertFalse(prs.isEmpty)
        if let lastSession = state.history.last {
            let text = state.shareSummary(for: lastSession, metric: true)
            XCTAssertTrue(text.contains("My Heavy Push"))
            XCTAssertTrue(text.contains("Barbell bench press"))
        }

        // Adaptive MacroFactor-style nutrition targets + Apple Fitness milestones
        var cutState = state
        cutState.profile.goals = [.fatLoss: 3]
        var bulkState = state
        bulkState.profile.goals = [.muscle: 3]
        let cutTargets = AdaptiveNutritionTargets.compute(training: cutState, activity: activity)
        let bulkTargets = AdaptiveNutritionTargets.compute(training: bulkState, activity: activity)
        XCTAssertLessThan(cutTargets.calories, bulkTargets.calories)
        XCTAssertGreaterThanOrEqual(cutTargets.proteinGrams, 140)

        let milestones = FitnessMilestone.evaluate(training: state, activity: activity, nutrition: NutritionState(), now: now)
        XCTAssertEqual(milestones.count, 10)
        XCTAssertTrue(milestones.first(where: { $0.id == "first-workout" })?.isUnlocked == true)

        // WithU-style Multi-Week Programs Catalog + Enrollment + Weekly Report + Monthly Challenges
        XCTAssertEqual(ProgramsCatalog.programs.count, 8)
        let shred = ProgramsCatalog.programs.first { $0.id == "shred-6wk" }!
        var enrolled = TrainingState()
        enrolled.enroll(in: shred, now: now)
        XCTAssertEqual(enrolled.profile.split, .upperLower)
        XCTAssertEqual(enrolled.profile.programWeeksOverride, 6)
        XCTAssertEqual(enrolled.profile.weekdays.count, 4)
        XCTAssertFalse(enrolled.plan.isEmpty)

        let challenges = MonthlyChallenge.evaluate(training: state, activity: activity, metric: true, now: now)
        XCTAssertEqual(challenges.count, 3)
        let weeklyReport = WeeklyPerformanceReport.build(training: state, activity: activity, nutrition: NutritionState(), now: now)
        XCTAssertGreaterThanOrEqual(weeklyReport.thisWeekWorkouts, 1)
    }
}
