import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public struct ActivityImport {
    public var days: [HealthDay]
    public var records: [ActivityRecord]
    public init(days: [HealthDay], records: [ActivityRecord]) {
        self.days = days
        self.records = records
    }
    @discardableResult
    public func apply(to state: inout ActivityState, training: TrainingState, calendar: Calendar = .current) -> Int {
        let sessionWindows = training.history.map { ($0.startedAt, $0.durationSeconds) }
        let keys = Set(days.map { calendar.startOfDay(for: $0.date) })
        if let source = days.first?.source {
            state.days.removeAll { $0.source == source && keys.contains(calendar.startOfDay(for: $0.date)) }
        }
        state.days.append(contentsOf: days)
        var inserted = 0
        for record in records where state.insert(record, confirmedSessions: sessionWindows) { inserted += 1 }
        return inserted
    }
}

public enum HealthImportError: Error, LocalizedError {
    case invalidFile, unreadable
    public var errorDescription: String? {
        switch self {
        case .invalidFile: return "Choose the export.xml file from an Apple Health export."
        case .unreadable: return "The file could not be read. Download it in Files and try again."
        }
    }
}

public final class ActivityHealthXML: NSObject, XMLParserDelegate {
    private struct RunningMean {
        var sum = 0.0, count = 0
        mutating func add(_ n: Double) { sum += n; count += 1 }
        var value: Double? { count > 0 ? sum / Double(count) : nil }
    }
    private struct Samples {
        var stepsBySource: [String: Double] = [:]
        var sleep: [DateInterval] = []
        var resting = RunningMean(), variability = RunningMean(), pulse = RunningMean()
    }
    private let calendar: Calendar
    private let dates = DateFormatter()
    private let cutoff: Date
    private var samples: [Date: Samples] = [:]
    private var records: [ActivityRecord] = []
    private var workout: ActivityRecord?
    private var sawRoot = false
    private init(calendar: Calendar, cutoff: Date) {
        self.calendar = calendar
        self.cutoff = cutoff
        super.init()
        dates.locale = Locale(identifier: "en_US_POSIX")
        dates.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
    }
    public static func read(url: URL, calendar: Calendar = .current, asOf: Date = Date()) throws -> ActivityImport {
        guard let stream = InputStream(url: url) else { throw HealthImportError.unreadable }
        return try read(parser: XMLParser(stream: stream), calendar: calendar, asOf: asOf)
    }
    public static func read(data: Data, calendar: Calendar = .current, asOf: Date = Date()) throws -> ActivityImport {
        try read(parser: XMLParser(data: data), calendar: calendar, asOf: asOf)
    }
    private static func read(parser: XMLParser, calendar: Calendar, asOf: Date) throws -> ActivityImport {
        let reader = ActivityHealthXML(calendar: calendar, cutoff: asOf)
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        guard parser.parse(), reader.sawRoot else { throw HealthImportError.invalidFile }
        let days: [HealthDay] = reader.samples.compactMap { date, values in
            var day = HealthDay(date, source: .export)
            // XML lacks Health's source-priority merge. Select one source total per day.
            if let steps = values.stepsBySource.values.max() { day.steps = Int(min(1_000_000, steps.rounded())) }
            day.restingPulse = values.resting.value
            day.variabilityMS = values.variability.value
            day.meanPulse = values.pulse.value
            let hours = Self.sleepHours(values.sleep)
            day.sleepHours = hours > 0 ? hours : nil
            return day.hasValues ? day : nil
        }
        return ActivityImport(days: days, records: reader.records)
    }
    public static func sleepHours(_ intervals: [DateInterval]) -> Double {
        var end = Date.distantPast, seconds = 0.0
        for span in intervals.sorted(by: { $0.start < $1.start }) {
            seconds += max(0, span.end.timeIntervalSince(max(span.start, end)))
            end = max(end, span.end)
        }
        return seconds / 3600
    }
    public func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                       qualifiedName qName: String?, attributes a: [String: String] = [:]) {
        if elementName == "HealthData" { sawRoot = true; return }
        guard sawRoot else { return }
        if elementName == "WorkoutStatistics", workout != nil, workout?.meters == nil,
           a["type"]?.hasPrefix("HKQuantityTypeIdentifierDistance") == true {
            workout?.meters = Self.distance(a["sum"], unit: a["unit"])
            return
        }
        if elementName == "Workout" {
            guard let start = a["startDate"].flatMap(dates.date(from:)), let end = a["endDate"].flatMap(dates.date(from:)),
                  end > start, end <= cutoff else { workout = nil; return }
            let raw = (a["workoutActivityType"] ?? "Other").replacingOccurrences(of: "HKWorkoutActivityType", with: "")
            let kind = Self.kind(raw)
            let value = a["duration"].flatMap(Double.init)
            let seconds: Double
            switch a["durationUnit"] {
            case "min": seconds = value.map { $0 * 60 } ?? end.timeIntervalSince(start)
            case "s": seconds = value ?? end.timeIntervalSince(start)
            case "hr": seconds = value.map { $0 * 3600 } ?? end.timeIntervalSince(start)
            default: seconds = end.timeIntervalSince(start)
            }
            let key = [raw, a["startDate"] ?? "", a["endDate"] ?? "", a["sourceName"] ?? ""].joined(separator: "|")
            workout = ActivityRecord(kind: kind, name: raw, start: start, duration: seconds,
                                     meters: Self.distance(a["totalDistance"], unit: a["totalDistanceUnit"]), source: .export, externalID: key)
            return
        }
        guard elementName == "Record", let type = a["type"], let value = a["value"] else { return }
        switch type {
        case "HKCategoryTypeIdentifierSleepAnalysis":
            guard value.contains("Asleep"), let start = a["startDate"].flatMap(dates.date(from:)),
                  let end = a["endDate"].flatMap(dates.date(from:)), end <= cutoff, end > start, end.timeIntervalSince(start) <= 86_400 else { return }
            let day = Self.sleepDay(for: end, calendar: calendar)
            samples[day, default: Samples()].sleep.append(DateInterval(start: start, end: end))
        case "HKQuantityTypeIdentifierStepCount", "HKQuantityTypeIdentifierRestingHeartRate",
             "HKQuantityTypeIdentifierHeartRateVariabilitySDNN", "HKQuantityTypeIdentifierHeartRate":
            guard let n = Double(value), n.isFinite, n >= 0, let end = a["endDate"].flatMap(dates.date(from:)), end <= cutoff else { return }
            let day = calendar.startOfDay(for: end)
            switch type {
            case "HKQuantityTypeIdentifierStepCount":
                if a["unit"] == "count", n <= 1_000_000 { samples[day, default: Samples()].stepsBySource[a["sourceName"] ?? "", default: 0] += n }
            case "HKQuantityTypeIdentifierRestingHeartRate":
                if a["unit"] == "count/min", (1...350).contains(n) { samples[day, default: Samples()].resting.add(n) }
            case "HKQuantityTypeIdentifierHeartRateVariabilitySDNN":
                if a["unit"] == "ms", n <= 5000 { samples[day, default: Samples()].variability.add(n) }
            default:
                if a["unit"] == "count/min", (1...350).contains(n) { samples[day, default: Samples()].pulse.add(n) }
            }
        default: break
        }
    }
    public func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "Workout", let item = workout {
            if item.isValid { records.append(item) }
            workout = nil
        }
    }
    public static func sleepDay(for end: Date, calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: end)
        return calendar.component(.hour, from: end) >= 18 ? (calendar.date(byAdding: .day, value: 1, to: start) ?? start) : start
    }
    private static func distance(_ raw: String?, unit: String?) -> Double? {
        guard let number = raw.flatMap(Double.init), number > 0, number.isFinite else { return nil }
        switch unit {
        case "km": return number * 1000
        case "mi": return number * 1609.344
        case "m": return number
        case "yd": return number * 0.9144
        default: return nil
        }
    }
    private static func kind(_ raw: String) -> ActivityKind {
        switch raw {
        case "Running": return .run
        case "Walking", "Hiking": return .walk
        case "Cycling", "HandCycling": return .cycle
        case "Flexibility", "MindAndBody", "Yoga", "Cooldown": return .mobility
        case "Other", "TraditionalStrengthTraining", "FunctionalStrengthTraining": return .other
        default: return .sport
        }
    }
}

