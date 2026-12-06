import Foundation

public enum ActivityKind: String, Codable, CaseIterable, Identifiable {
    case walk = "Walking", run = "Running", cycle = "Cycling", sport = "Sport", mobility = "Mobility", other = "Other"
    public var id: Self { self }
    public var symbol: String {
        switch self {
        case .walk: return "figure.walk"
        case .run: return "figure.run"
        case .cycle: return "bicycle"
        case .sport: return "sportscourt"
        case .mobility: return "figure.cooldown"
        case .other: return "figure.mixed.cardio"
        }
    }
}

public enum ActivitySource: String, Codable { case manual, gps, export, healthKit, motion }

public struct RouteFix: Codable, Equatable {
    public var latitude, longitude: Double
    public var altitude: Double?
    public var time: Date
    public init(latitude: Double, longitude: Double, altitude: Double?, time: Date) {
        self.latitude = latitude
        self.longitude = longitude
        self.altitude = altitude
        self.time = time
    }
    public func distance(to next: Self) -> Double {
        let rad = Double.pi / 180
        let h = pow(sin((next.latitude - latitude) * rad / 2), 2)
            + cos(latitude * rad) * cos(next.latitude * rad) * pow(sin((next.longitude - longitude) * rad / 2), 2)
        return 12_742_000 * asin(sqrt(min(1, max(0, h))))
    }
}

public struct RouteSummary {
    public var meters: Double = 0
    public var ascent: Double?
    public var kilometerSeconds: [Double] = []
    public init(_ points: [RouteFix]) {
        guard let first = points.first else { return }
        var lastSplit = first.time
        var nextSplit = 1_000.0
        var elevation = first.altitude
        for (a, b) in zip(points, points.dropFirst()) {
            let elapsed = b.time.timeIntervalSince(a.time)
            guard elapsed > 0 else { continue }
            let segment = a.distance(to: b)
            while meters + segment >= nextSplit && segment > 0 {
                let time = a.time.addingTimeInterval(elapsed * (nextSplit - meters) / segment)
                kilometerSeconds.append(time.timeIntervalSince(lastSplit))
                lastSplit = time
                nextSplit += 1_000
            }
            meters += segment
            if let height = b.altitude {
                if let anchor = elevation {
                    ascent = ascent ?? 0
                    if abs(height - anchor) >= 3 {
                        ascent = (ascent ?? 0) + max(0, height - anchor)
                        elevation = height
                    }
                } else { elevation = height }
            }
        }
    }
}

public struct ActivityRecord: Identifiable, Codable {
    public var id = UUID()
    public var kind: ActivityKind
    public var name: String
    public var start: Date
    public var duration: Double
    public var meters: Double?
    public var effort: Int?
    public var source: ActivitySource
    public var externalID: String?
    public var route: [RouteFix]
    public var heart: [PulseSample]
    public init(kind: ActivityKind, name: String = "", start: Date, duration: Double, meters: Double? = nil,
                effort: Int? = nil, source: ActivitySource = .manual, externalID: String? = nil,
                route: [RouteFix] = [], heart: [PulseSample] = []) {
        self.kind = kind
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? kind.rawValue : name
        self.start = start
        self.duration = duration
        self.meters = meters
        self.effort = effort
        self.source = source
        self.externalID = externalID
        self.route = route
        self.heart = heart
    }
    public var load: Double? { effort.map { duration / 60 * Double($0) } }
    public var isValid: Bool {
        duration.isFinite && duration > 0 && duration <= 7 * 86_400
            && (meters.map { $0.isFinite && $0 >= 0 && $0 < 100_000_000 } ?? true)
            && (effort.map { (1...10).contains($0) } ?? true)
    }
}

public struct PulseSample: Codable {
    public let time: Date
    public let bpm: Double
    public init(time: Date, bpm: Double) { self.time = time; self.bpm = bpm }
}

public struct HealthDay: Codable {
    public var date: Date
    public var source: ActivitySource
    public var steps: Int?
    public var sleepHours, restingPulse, variabilityMS, meanPulse: Double?
    public var energy: Int?
    public init(_ date: Date, source: ActivitySource = .manual) { self.date = date; self.source = source }
    public var hasValues: Bool {
        steps != nil || sleepHours != nil || restingPulse != nil || variabilityMS != nil || meanPulse != nil || energy != nil
    }
    mutating func overlay(_ other: Self) {
        steps = other.steps ?? steps
        sleepHours = other.sleepHours ?? sleepHours
        restingPulse = other.restingPulse ?? restingPulse
        variabilityMS = other.variabilityMS ?? variabilityMS
        meanPulse = other.meanPulse ?? meanPulse
        energy = other.energy ?? energy
    }
}

public struct ActivityState: Codable {
    public var records: [ActivityRecord] = []
    public var days: [HealthDay] = []
    public var recoveryDays: Set<Date> = []
    public var scheduledDays: Set<Date> = []
    /// Optional, individually chosen boundaries in beats per minute.
    public var zoneBoundaries: [Int]?
    public var bodyMeasurements: [BodyMeasurementEntry] = []
    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        records = try c.decodeIfPresent([ActivityRecord].self, forKey: .records) ?? []
        days = try c.decodeIfPresent([HealthDay].self, forKey: .days) ?? []
        recoveryDays = try c.decodeIfPresent(Set<Date>.self, forKey: .recoveryDays) ?? []
        scheduledDays = try c.decodeIfPresent(Set<Date>.self, forKey: .scheduledDays) ?? []
        zoneBoundaries = try c.decodeIfPresent([Int].self, forKey: .zoneBoundaries)
        bodyMeasurements = try c.decodeIfPresent([BodyMeasurementEntry].self, forKey: .bodyMeasurements) ?? []
    }
    public func health(on date: Date, calendar: Calendar = .current) -> HealthDay {
        var result = HealthDay(date)
        for source in [ActivitySource.motion, .export, .healthKit, .manual] {
            if let day = days.first(where: { $0.source == source && calendar.isDate($0.date, inSameDayAs: date) }) {
                result.overlay(day)
            }
        }
        return result
    }
    public mutating func saveHealth(_ value: HealthDay, calendar: Calendar = .current) {
        days.removeAll { $0.source == value.source && calendar.isDate($0.date, inSameDayAs: value.date) }
        if value.hasValues { days.append(value) }
    }
    public static func sameWindow(_ start: Date, _ duration: Double, _ other: Date, _ otherDuration: Double) -> Bool {
        let delta = abs(start.timeIntervalSince(other))
        return delta <= min(120, min(duration, otherDuration) * 0.1)
            && abs(duration - otherDuration) <= max(10, min(duration, otherDuration) * 0.1)
    }
    @discardableResult
    public mutating func insert(_ value: ActivityRecord, confirmedSessions: [(Date, Double)] = []) -> Bool {
        guard value.isValid, !records.contains(where: { $0.id == value.id }) else { return false }
        let imported = value.source == .export || value.source == .healthKit
        if imported, confirmedSessions.contains(where: { Self.sameWindow(value.start, value.duration, $0.0, $0.1) }) {
            return false
        }
        if let index = records.firstIndex(where: { row in
            if let key = value.externalID, row.externalID == key { return true }
            let existingImport = row.source == .export || row.source == .healthKit
            return row.kind == value.kind && (imported || existingImport)
                && Self.sameWindow(row.start, row.duration, value.start, value.duration)
        }) {
            // Keep the user's local route and exertion. Supplement it with measured values.
            var preferred = imported ? records[index] : value
            let supplement = imported ? value : records[index]
            preferred.id = records[index].id
            if preferred.heart.count < supplement.heart.count { preferred.heart = supplement.heart }
            preferred.meters = preferred.meters ?? supplement.meters
            preferred.effort = preferred.effort ?? supplement.effort
            preferred.externalID = preferred.externalID ?? supplement.externalID
            records[index] = preferred
            return false
        }
        records.append(value)
        return true
    }
    public func zoneCounts(for activity: ActivityRecord) -> [Int]? {
        guard let cuts = zoneBoundaries, cuts.count == 4, cuts == cuts.sorted(), Set(cuts).count == 4,
              !activity.heart.isEmpty else { return nil }
        var counts = Array(repeating: 0, count: 5)
        for point in activity.heart where point.bpm.isFinite && point.bpm > 0 {
            counts[cuts.filter { point.bpm >= Double($0) }.count] += 1
        }
        return counts
    }
}
