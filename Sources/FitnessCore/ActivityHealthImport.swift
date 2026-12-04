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
        let sessionWindows = training.history.map { session in
            let kinds = Set(session.sets.compactMap { set -> ActivityKind? in
                guard let movement = training.exercise(id: set.exerciseID)?.movement else { return nil }
                switch movement {
                case .run: return .run
                case .walk: return .walk
                case .cycle: return .cycle
                case .mobility: return .mobility
                case .sport: return .sport
                default: return .other
                }
            })
            return (session.startedAt, session.durationSeconds, kinds)
        }
        let keys = Set(days.map { calendar.startOfDay(for: $0.date) })
        if let source = days.first?.source {
            state.days.removeAll { $0.source == source && keys.contains(calendar.startOfDay(for: $0.date)) }
        }
        state.days.append(contentsOf: days)
        var inserted = 0
        for record in records {
            let matching = sessionWindows.filter { $0.2.contains(record.kind) }.map { ($0.0, $0.1) }
            if state.insert(record, confirmedSessions: matching) { inserted += 1 }
        }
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
    private var workoutEnd: Date?
    private var workoutEnds: [Date] = []
    private var sawRoot = false
    private var firstElement = true
    private var pulsePass = false
    private var workoutDays: [Date: [Int]] = [:]
    private init(calendar: Calendar, cutoff: Date) {
        self.calendar = calendar
        self.cutoff = cutoff
        super.init()
        dates.locale = Locale(identifier: "en_US_POSIX")
        dates.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
    }
    public static func read(url: URL, calendar: Calendar = .current, asOf: Date = Date()) throws -> ActivityImport {
        try read(calendar: calendar, asOf: asOf) {
            guard let stream = InputStream(url: url) else { throw HealthImportError.unreadable }
            return XMLParser(stream: stream)
        }
    }
    public static func read(data: Data, calendar: Calendar = .current, asOf: Date = Date()) throws -> ActivityImport {
        try read(calendar: calendar, asOf: asOf) { XMLParser(data: data) }
    }
    private static func read(calendar: Calendar, asOf: Date, parserFactory: () throws -> XMLParser) throws -> ActivityImport {
        let reader = ActivityHealthXML(calendar: calendar, cutoff: asOf)
        func pass() throws {
            let parser = try parserFactory()
            parser.shouldResolveExternalEntities = false
            parser.delegate = reader
            guard parser.parse(), reader.sawRoot else { throw HealthImportError.invalidFile }
        }
        try pass()
        if !reader.records.isEmpty && reader.samples.values.contains(where: { $0.pulse.count > 0 }) {
            // Index imported workouts before looking up pulse samples. A second streaming
            // pass avoids retaining years of unrelated raw heart measurements in RAM.
            for (index, record) in reader.records.enumerated() {
                var cursor = calendar.startOfDay(for: record.start)
                let end = reader.workoutEnds[index]
                while cursor <= end {
                    reader.workoutDays[cursor, default: []].append(index)
                    guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                    cursor = next
                }
            }
            reader.pulsePass = true
            reader.firstElement = true
            try pass()
        }
        let days: [HealthDay] = reader.samples.compactMap { date, values in
            var day = HealthDay(date, source: .export)
            // XML lacks Health's source-priority merge. Select one source total per day.
            if let steps = values.stepsBySource.values.max() { day.steps = Int(min(1_000_000, steps.rounded())) }
            day.restingPulse = values.resting.value
            day.variabilityMS = values.variability.value
            day.meanPulse = values.pulse.value
            let hours = Self.sleepHours(values.sleep)
            day.sleepHours = hours > 0 && hours <= 24 ? hours : nil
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
        if firstElement {
            firstElement = false
            sawRoot = elementName == "HealthData"
            if !sawRoot { parser.abortParsing() }
            return
        }
        guard sawRoot else { return }
        if pulsePass {
            guard elementName == "Record", a["type"] == "HKQuantityTypeIdentifierHeartRate",
                  a["unit"] == "count/min", let n = a["value"].flatMap(Double.init), (1...350).contains(n),
                  let time = (a["startDate"] ?? a["endDate"]).flatMap(dates.date(from:)) else { return }
            for i in workoutDays[calendar.startOfDay(for: time)] ?? [] {
                if time >= records[i].start && time <= workoutEnds[i] {
                    records[i].heart.append(.init(time: time, bpm: n))
                }
            }
            return
        }
        if elementName == "WorkoutStatistics", workout != nil, workout?.meters == nil,
           a["type"]?.hasPrefix("HKQuantityTypeIdentifierDistance") == true {
            workout?.meters = Self.distance(a["sum"], unit: a["unit"])
            return
        }
        if elementName == "Workout" {
            guard let start = a["startDate"].flatMap(dates.date(from:)), let end = a["endDate"].flatMap(dates.date(from:)),
                  end > start, end <= cutoff, end.timeIntervalSince(start) <= 7 * 86_400 else { workout = nil; workoutEnd = nil; return }
            workoutEnd = end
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
        if !pulsePass, elementName == "Workout", let item = workout, let end = workoutEnd {
            if item.isValid { records.append(item); workoutEnds.append(end) }
            workout = nil
            workoutEnd = nil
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
