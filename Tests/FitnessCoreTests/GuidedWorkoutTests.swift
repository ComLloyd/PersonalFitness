import XCTest
@testable import FitnessCore

final class GuidedWorkoutTests: XCTestCase {
    var today: Date { Date(timeIntervalSince1970: 1_720_000_000) }
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }

    func testPrepareCountdownAndRepPacingNeverAutoLogSets() {
        var state = TrainingState()
        XCTAssertTrue(state.startManual(ids: ["squat", "wall-sit"], now: today))
        let workout = state.active!

        var machine = GuidedWorkoutMachine(repPacingEnabled: true, repCadenceSeconds: 2.0)
        let initCues = machine.syncOrRestore(workout: workout, training: state, prepareSeconds: 4)
        XCTAssertTrue(initCues.contains { if case .workoutIntro = $0 { return true }; return false })
        XCTAssertTrue(initCues.contains { if case .prepare = $0 { return true }; return false })

        // Tick through 4s prepare countdown -> emits 3, 2, 1, begin exactly once each
        var emitted: [GuidedCue] = []
        for _ in 0..<16 {
            emitted += machine.tick(deltaSeconds: 0.25, workout: workout, training: state).cues
        }
        XCTAssertEqual(emitted.filter { $0 == .countdown(3) }.count, 1)
        XCTAssertEqual(emitted.filter { $0 == .countdown(2) }.count, 1)
        XCTAssertEqual(emitted.filter { $0 == .countdown(1) }.count, 1)
        XCTAssertEqual(emitted.filter { $0 == .begin }.count, 1)

        // Now in activeReps -> tick 6 seconds -> emits repCount 1, 2, 3, but workout.sets stays EMPTY!
        var repCues: [GuidedCue] = []
        for _ in 0..<24 {
            repCues += machine.tick(deltaSeconds: 0.25, workout: workout, training: state).cues
        }
        XCTAssertTrue(repCues.contains(.repCount(1)))
        XCTAssertTrue(repCues.contains(.repCount(2)))
        XCTAssertTrue(repCues.contains(.repCount(3)))
        XCTAssertTrue(state.active!.sets.isEmpty)
    }

    func testTimedSetAutoCompletesAndRecoverySupportsExtendAndSkip() {
        var state = TrainingState()
        XCTAssertTrue(state.startManual(ids: ["wall-sit", "squat"], now: today))
        let workout = state.active!

        var machine = GuidedWorkoutMachine()
        _ = machine.syncOrRestore(workout: workout, training: state, prepareSeconds: 3)
        _ = machine.startImmediately(workout: workout, training: state)
        guard case .activeTimed(let total, _) = machine.phase else {
            return XCTFail("Expected activeTimed for wall-sit")
        }

        // Pausing emits zero cues and freezes timer
        machine.isPaused = true
        let pausedTick = machine.tick(deltaSeconds: 5.0, workout: workout, training: state)
        XCTAssertTrue(pausedTick.cues.isEmpty)
        XCTAssertFalse(pausedTick.timedSetCompleted)
        machine.isPaused = false

        // Tick through full duration -> auto-completes timed set
        var completed = false
        var allCues: [GuidedCue] = []
        for _ in 0..<(total * 4 + 2) {
            let r = machine.tick(deltaSeconds: 0.25, workout: workout, training: state)
            allCues += r.cues
            if r.timedSetCompleted { completed = true; break }
        }
        XCTAssertTrue(completed)
        XCTAssertTrue(allCues.contains(.setComplete))

        // Confirm set -> enters recovery, supports extend + skip
        XCTAssertTrue(state.log(exerciseID: "wall-sit", reps: 0, kg: 0, seconds: total, meters: 0, effort: 7, now: today))
        let restCues = machine.advanceAfterSetLogged(workout: state.active!, training: state)
        XCTAssertTrue(restCues.contains { if case .recovery = $0 { return true }; return false })
        if case .recovery(let leftBefore, _, _, _) = machine.phase {
            machine.extendRecovery(by: 15)
            if case .recovery(let leftAfter, _, _, _) = machine.phase {
                XCTAssertEqual(leftAfter, leftBefore + 15)
            } else { XCTFail("Expected recovery after extend") }
        } else { XCTFail("Expected recovery phase") }

        let skipCues = machine.skipRecovery(workout: state.active!, training: state)
        XCTAssertEqual(skipCues, [.begin])
    }

    func testRestoreResumesAtFirstIncompleteSetAndMultiWeekProjectionWorks() {
        var state = TrainingState()
        state.profile.weekdays = [2, 4, 6]
        state.refreshPlan(now: today, calendar: cal)
        let nextWeekStart = cal.date(byAdding: .day, value: 7, to: cal.startOfDay(for: today))!
        let projected = state.projectedPlan(forWeekStarting: nextWeekStart, calendar: cal)
        XCTAssertEqual(projected.count, 3)

        XCTAssertTrue(state.startManual(ids: ["squat", "bridge"], now: today))
        let targetSets = state.active!.items[0].sets
        for i in 0..<targetSets {
            XCTAssertTrue(state.log(exerciseID: "squat", reps: 8, kg: 0, seconds: 0, meters: 0, effort: 6, expectedCount: i, now: today))
        }
        var restoredMachine = GuidedWorkoutMachine()
        _ = restoredMachine.syncOrRestore(workout: state.active!, training: state)
        XCTAssertEqual(restoredMachine.exerciseIndex, 1)
        XCTAssertEqual(restoredMachine.setNumber, 1)
    }

    func testRecentFoodsDeduplicatesMostRecentFirst() {
        var nutrition = NutritionState()
        let oats = NutritionFood(name: "Oats", unit: .grams, referenceAmount: 100, facts: .init(proteinGrams: 12, energyKcal: 380))
        let eggs = NutritionFood(name: "Eggs", unit: .servings, referenceAmount: 1, facts: .init(proteinGrams: 6, energyKcal: 70))
        XCTAssertTrue(nutrition.log(food: oats, amount: 50, meal: .breakfast, at: today))
        XCTAssertTrue(nutrition.log(food: eggs, amount: 2, meal: .lunch, at: today.addingTimeInterval(3600)))
        XCTAssertTrue(nutrition.log(food: oats, amount: 60, meal: .snack, at: today.addingTimeInterval(7200)))
        let recent = nutrition.recentFoods()
        XCTAssertEqual(recent.map(\.name), ["Oats", "Eggs"])
    }

    func testMotionRepDetectorCountsCleanCyclesAndRejectsJitter() {
        var detector = MotionRepDetector(thresholdG: 0.22, minCycleSeconds: 1.1)
        // Simulate 3 clean 2.0-second vertical cycles at 30 Hz (amplitude 0.45g, trough first -> peak -> neutral)
        let dt = 1.0 / 30.0
        var t = 0.0
        for _ in 0..<3 {
            for step in 0..<60 {
                let phase = (Double(step) / 60.0) * 2.0 * .pi
                let g = -0.45 * sin(phase)
                detector.process(verticalG: g, timestamp: t)
                t += dt
            }
        }
        // Settle back to neutral
        for _ in 0..<15 {
            detector.process(verticalG: 0, timestamp: t)
            t += dt
        }
        XCTAssertEqual(detector.detectedReps, 3)

        // Small jitter (±0.08g) should never register false reps
        for step in 0..<90 {
            let jitter = (step % 2 == 0 ? 0.08 : -0.08)
            detector.process(verticalG: jitter, timestamp: t)
            t += dt
        }
        XCTAssertEqual(detector.detectedReps, 3)

        detector.reset()
        XCTAssertEqual(detector.detectedReps, 0)
    }

    func testPhasedProgramAndExpandedCatalogAreValid() {
        XCTAssertGreaterThanOrEqual(TrainingLibrary.exercises.count, 75)
        var state = TrainingState()
        state.profile.experience = .intermediate
        state.profile.goals = [.strength: 3, .running: 2]
        state.profile.weekdays = [2, 4, 6]
        state.refreshPlan(now: today, calendar: cal)
        let summary = state.programSummary(now: today, calendar: cal)
        XCTAssertEqual(summary.totalWeeks, 8)
        XCTAssertEqual(summary.phase, .foundation)
        XCTAssertFalse(summary.outcomes.isEmpty)
        XCTAssertFalse(summary.progressionStrategy.isEmpty)
    }

    func testNutritionFavoritesFrequentCopyMealAndCatalogStaples() {
        XCTAssertGreaterThanOrEqual(NutritionCatalog.staples.count, 30)
        XCTAssertTrue(NutritionCatalog.staples.allSatisfy(\.isValid))

        var nutrition = NutritionState()
        let oats = NutritionCatalog.staples[0]
        let eggs = NutritionCatalog.staples[2]
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!

        XCTAssertTrue(nutrition.log(food: oats, amount: 80, meal: .breakfast, at: yesterday))
        XCTAssertTrue(nutrition.log(food: eggs, amount: 2, meal: .breakfast, at: yesterday))
        XCTAssertTrue(nutrition.log(food: oats, amount: 40, meal: .snack, at: yesterday))

        nutrition.toggleFavorite(food: oats)
        XCTAssertTrue(nutrition.isFavorite(foodID: oats.id))
        XCTAssertEqual(nutrition.favoriteFoods().map(\.id), [oats.id])
        XCTAssertEqual(nutrition.frequentFoods().first?.id, oats.id)

        let copied = nutrition.copyMeal(from: yesterday, meal: .breakfast, to: today, calendar: cal)
        XCTAssertEqual(copied, 2)
        XCTAssertEqual(nutrition.summary(on: today, calendar: cal).foodCount, 2)
    }

    func testStartAnyDayStaleReplacementWeekCalendarAndLiveAdaptation() {
        var state = TrainingState()
        state.profile.weekdays = [2, 4, 6]
        state.refreshPlan(now: today, calendar: cal)

        // Week calendar populates every training weekday in the week
        let weekStart = cal.dateInterval(of: .weekOfYear, for: today)!.start
        let weekMap = state.weekCalendarPlan(forWeekStarting: weekStart, now: today, calendar: cal)
        XCTAssertEqual(weekMap.count, 3)

        // Start a future day easily with Harder preset
        let futureDay = state.plan.last!
        XCTAssertTrue(state.startDay(futureDay, preset: .harder, now: today, calendar: cal))
        XCTAssertNotNil(state.active)

        // Simulate stale active workout from yesterday (0 sets) -> starting a fresh adaptive workout replaces it cleanly
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!
        state.active?.startedAt = yesterday
        XCTAssertTrue(state.isStaleActive(asOf: today, calendar: cal))
        XCTAssertTrue(state.startAdaptiveSession(focus: .upper, minutes: 20, now: today, calendar: cal))
        XCTAssertFalse(state.isStaleActive(asOf: today, calendar: cal))

        // Live intra-workout adaptation on easy vs hard effort
        let firstItem = state.active!.items[0]
        let originalReps = firstItem.reps
        XCTAssertTrue(state.log(exerciseID: firstItem.exerciseID, reps: max(1, originalReps), kg: firstItem.kg, seconds: firstItem.seconds, meters: 0, effort: 5, now: today))
        if firstItem.sets > 1 {
            let note = state.adaptActiveAfterSet(exerciseID: firstItem.exerciseID, effort: 5)
            XCTAssertNotNil(note)
        }
    }
}
