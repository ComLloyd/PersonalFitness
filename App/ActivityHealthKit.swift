#if HEALTHKIT
import Foundation
import HealthKit
import FitnessCore

enum ActivityHealthKit {
    static func sync() async throws -> ActivityImport {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthImportError.unreadable }
        let store = HKHealthStore()
        let calendar = Calendar.current
        let end = Date()
        let start = calendar.date(byAdding: .day, value: -27, to: calendar.startOfDay(for: end))!
        let identifiers: [HKQuantityTypeIdentifier] = [.stepCount, .restingHeartRate, .heartRateVariabilitySDNN, .heartRate]
        let quantities = identifiers.compactMap { HKObjectType.quantityType(forIdentifier: $0) }
        let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!
        let workoutType = HKObjectType.workoutType()
        var types = Set<HKObjectType>(quantities)
        types.insert(sleepType)
        types.insert(workoutType)
        try await store.requestAuthorization(toShare: [], read: types)
        var days: [Date: HealthDay] = [:]
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let pulseUnit = HKUnit.count().unitDivided(by: .minute())
        // Apple's statistics query handles cross-device cumulative step merging.
        for (identifier, option, unit) in [(HKQuantityTypeIdentifier.stepCount, HKStatisticsOptions.cumulativeSum, HKUnit.count()),
                                            (.restingHeartRate, .discreteAverage, pulseUnit),
                                            (.heartRateVariabilitySDNN, .discreteAverage, .secondUnit(with: .milli))] {
            guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { continue }
            let rows: [(Date, Double)] = try await withCheckedThrowingContinuation { continuation in
                let query = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: predicate,
                                                        options: option, anchorDate: start, intervalComponents: DateComponents(day: 1))
                query.initialResultsHandler = { _, results, error in
                    if let error { continuation.resume(throwing: error); return }
                    var values: [(Date, Double)] = []
                    results?.enumerateStatistics(from: start, to: end) { statistic, _ in
                        let value = option == .cumulativeSum ? statistic.sumQuantity() : statistic.averageQuantity()
                        if let value { values.append((statistic.startDate, value.doubleValue(for: unit))) }
                    }
                    continuation.resume(returning: values)
                }
                store.execute(query)
            }
            for (date, value) in rows {
                let key = calendar.startOfDay(for: date)
                var day = days[key] ?? HealthDay(key, source: .healthKit)
                if identifier == .stepCount { day.steps = Int(value.rounded()) }
                else if identifier == .restingHeartRate { day.restingPulse = value }
                else { day.variabilityMS = value }
                days[key] = day
            }
        }
        let sleep = try await read(store, sleepType, predicate) as? [HKCategorySample] ?? []
        let asleep = Set([HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue, HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                          HKCategoryValueSleepAnalysis.asleepDeep.rawValue, HKCategoryValueSleepAnalysis.asleepREM.rawValue])
        let nights = Dictionary(grouping: sleep.filter { asleep.contains($0.value) && $0.endDate > $0.startDate }) {
            ActivityHealthXML.sleepDay(for: $0.endDate, calendar: calendar)
        }
        for (date, samples) in nights {
            var day = days[date] ?? HealthDay(date, source: .healthKit)
            day.sleepHours = ActivityHealthXML.sleepHours(samples.map { DateInterval(start: $0.startDate, end: $0.endDate) })
            days[date] = day
        }
        let workouts = try await read(store, workoutType, predicate) as? [HKWorkout] ?? []
        let heartType = HKObjectType.quantityType(forIdentifier: .heartRate)!
        let heartSamples = try await read(store, heartType, predicate) as? [HKQuantitySample] ?? []
        let byDay = Dictionary(grouping: heartSamples) { calendar.startOfDay(for: $0.startDate) }
        for (date, values) in byDay {
            var day = days[date] ?? HealthDay(date, source: .healthKit)
            day.meanPulse = values.reduce(0) { $0 + $1.quantity.doubleValue(for: pulseUnit) } / Double(values.count)
            days[date] = day
        }
        var records: [ActivityRecord] = []
        for workout in workouts {
            let kind: ActivityKind
            switch workout.workoutActivityType {
            case .walking, .hiking: kind = .walk
            case .running: kind = .run
            case .cycling, .handCycling: kind = .cycle
            case .flexibility, .yoga, .cooldown, .mindAndBody: kind = .mobility
            case .traditionalStrengthTraining, .functionalStrengthTraining, .other: kind = .other
            default: kind = .sport
            }
            var cursor = calendar.startOfDay(for: workout.startDate)
            var points: [PulseSample] = []
            while cursor <= workout.endDate {
                for sample in byDay[cursor] ?? [] where sample.startDate >= workout.startDate && sample.startDate <= workout.endDate {
                    points.append(.init(time: sample.startDate, bpm: sample.quantity.doubleValue(for: pulseUnit)))
                }
                guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }
            records.append(ActivityRecord(kind: kind, name: kind == .other ? "Health workout" : kind.rawValue,
                                          start: workout.startDate, duration: workout.duration,
                                          meters: workout.totalDistance?.doubleValue(for: .meter()), source: .healthKit,
                                          externalID: workout.uuid.uuidString, heart: points))
        }
        return .init(days: Array(days.values), records: records)
    }
    private static func read(_ store: HKHealthStore, _ type: HKSampleType, _ predicate: NSPredicate) async throws -> [HKSample] {
        try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: samples ?? []) }
            }
            store.execute(query)
        }
    }
}
#endif

