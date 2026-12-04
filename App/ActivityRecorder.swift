import SwiftUI
import CoreLocation
import FitnessCore

enum ActivityUnits {
    static func time(_ seconds: Double) -> String {
        let n = max(0, Int(seconds.rounded()))
        if n < 60 { return "\(n) sec" }
        if n < 3600 { return "\(n / 60) min" }
        return "\(n / 3600) hr \(n % 3600 / 60) min"
    }
    static func distance(_ meters: Double, metric: Bool) -> String {
        "\(number(meters / (metric ? 1000 : 1609.344))) \(metric ? "km" : "mi")"
    }
    static func weight(_ kg: Double, metric: Bool) -> String {
        "\(number(metric ? kg : kg * 2.20462)) \(metric ? "kg" : "lb")"
    }
    static func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1))) }
    static func performanceValue(_ value: Double, unit: String, metric: Bool) -> Double {
        guard !metric else { return value }
        switch unit {
        case "km/h": return value / 1.609344
        case "kg estimated 1RM": return value * 2.20462
        default: return value
        }
    }
    static func performanceUnit(_ unit: String, metric: Bool) -> String {
        guard !metric else { return unit }
        switch unit {
        case "km/h": return "mph"
        case "kg estimated 1RM": return "lb estimated 1RM"
        default: return unit
        }
    }
    static func performance(_ value: Double, unit: String, metric: Bool) -> String {
        number(performanceValue(value, unit: unit, metric: metric)) + " " + performanceUnit(unit, metric: metric)
    }
    static func pace(_ seconds: Double, meters: Double, metric: Bool) -> String {
        guard meters > 0 else { return "—" }
        let perUnit = Int((seconds / meters * (metric ? 1000 : 1609.344)).rounded())
        return String(format: "%d:%02d / %@", perUnit / 60, perUnit % 60, metric ? "km" : "mi")
    }
}

@MainActor
final class ActivityLocationRecorder: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published private(set) var points: [RouteFix] = []
    @Published private(set) var meters = 0.0
    @Published private(set) var start: Date?
    @Published private(set) var end: Date?
    @Published private(set) var message: String?
    static var backgroundAvailable: Bool {
        (Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String])?.contains("location") == true
    }
    @Published var continueWhenLocked = false
    private var waiting = false
    private var previousIdleTimer = false
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
        manager.activityType = .fitness
    }
    func begin() {
        guard start == nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined: waiting = true; manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            waiting = false
            points = []; meters = 0; end = nil; start = .now
            message = "Waiting for an accurate location…"
            previousIdleTimer = UIApplication.shared.isIdleTimerDisabled
            if continueWhenLocked && Self.backgroundAvailable {
                manager.allowsBackgroundLocationUpdates = true
                manager.showsBackgroundLocationIndicator = true
            } else {
                UIApplication.shared.isIdleTimerDisabled = true
            }
            manager.startUpdatingLocation()
        default: message = "Location access is unavailable. Allow While Using the App in Settings or log your activity manually."
        }
    }
    func finish() {
        waiting = false
        guard start != nil, end == nil else { return }
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        UIApplication.shared.isIdleTimerDisabled = previousIdleTimer
        end = .now
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            if waiting, status != .notDetermined { waiting = false; begin() }
            if status == .denied || status == .restricted {
                finish()
                message = "Location access is unavailable. You can save elapsed time."
            }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let description = error.localizedDescription
        Task { @MainActor in
            message = description
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let samples = locations.map {
            (lat: $0.coordinate.latitude, lon: $0.coordinate.longitude,
             hAcc: $0.horizontalAccuracy, vAcc: $0.verticalAccuracy,
             alt: $0.altitude, time: $0.timestamp)
        }
        Task { @MainActor in
            guard let start, end == nil else { return }
            for sample in samples where sample.time >= start && sample.hAcc >= 0 && sample.hAcc <= 40 {
                let fix = RouteFix(latitude: sample.lat, longitude: sample.lon,
                                   altitude: (0...12).contains(sample.vAcc) ? sample.alt : nil, time: sample.time)
                if let previous = points.last {
                    let seconds = fix.time.timeIntervalSince(previous.time)
                    let segment = previous.distance(to: fix)
                    guard seconds > 0, segment >= 3, segment / seconds < 40 else { continue }
                    meters += segment
                }
                points.append(fix)
                message = nil
            }
        }
    }
}

struct ActivityLogView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.scenePhase) var scenePhase
    @StateObject private var gps = ActivityLocationRecorder()
    @State private var kind = ActivityKind.walk
    @State private var name = ""
    @State private var finish = Date()
    @State private var minutes = ""
    @State private var distance = ""
    @State private var effort: Int?
    @State private var route = false
    @State private var error = ""
    @State private var discard = false
    private var metric: Bool { store.data.preferences.metric }

    var body: some View {
        Form {
            if gps.start == nil {
                Picker("Entry", selection: $route) { Text("Manual").tag(false); Text("GPS").tag(true) }.pickerStyle(.segmented)
            }
            Section("Activity") {
                Picker("Type", selection: $kind) { ForEach(ActivityKind.allCases) { Text($0.rawValue).tag($0) } }.disabled(gps.start != nil)
                if [.sport, .other, .mobility].contains(kind) { TextField("Activity name (optional)", text: $name) }
            }
            if route {
                Section {
                    if let start = gps.start {
                        TimelineView(.periodic(from: start, by: 1)) { clock in
                            LabeledContent("Elapsed", value: Duration.seconds(Int((gps.end ?? clock.date).timeIntervalSince(start))).formatted(.time(pattern: .hourMinuteSecond)))
                        }
                        LabeledContent("GPS distance", value: ActivityUnits.distance(gps.meters, metric: metric))
                        if gps.points.count >= 2 { ActivityRoutePlot(points: gps.points).frame(height: 170) }
                        if gps.end == nil { Button("Finish recording", systemImage: "stop.circle", action: gps.finish) }
                    } else {
                        if ActivityLocationRecorder.backgroundAvailable {
                            Toggle("Continue when locked", isOn: $gps.continueWhenLocked)
                        }
                        Button("Start recording", systemImage: "location.circle", action: gps.begin)
                    }
                    if let message = gps.message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                } footer: { Text(gps.continueWhenLocked ? "GPS continues through screen lock until you finish recording. iOS shows a location indicator while recording in the background." : "Keep this screen open while recording. Locking your phone or leaving the app ends foreground recording.") }
            } else {
                Section("Completed activity") {
                    DatePicker("Finished", selection: $finish, in: ...Date())
                    LabeledContent("Minutes") { TextField("Required", text: $minutes).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityLabel("Duration in minutes") }
                    LabeledContent(metric ? "Kilometers" : "Miles") { TextField("Optional", text: $distance).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityLabel("Distance") }
                }
            }
            Section {
                Picker("Perceived effort", selection: $effort) {
                    Text("Unrated").tag(nil as Int?)
                    ForEach(1...10, id: \.self) { Text("\($0) / 10").tag($0 as Int?) }
                }
            } footer: { Text("An effort rating lets this activity contribute to your effort-based training load.") }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            if !route || gps.end != nil { Button("Save activity") { save() } }
            if gps.start != nil { Button("Discard recording", role: .destructive) { discard = true } }
        }.darkListStyle().navigationTitle("Log activity")
        .interactiveDismissDisabled(gps.start != nil)
        .toolbar {
            if gps.start == nil { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }.confirmationDialog("Discard this recording?", isPresented: $discard) {
            Button("Discard recording", role: .destructive) { gps.finish(); dismiss() }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .background && !gps.continueWhenLocked { gps.finish() } }
        .onDisappear { gps.finish() }
    }
    private func save() {
        let item: ActivityRecord
        if route, let start = gps.start, let end = gps.end {
            item = .init(kind: kind, name: name, start: start, duration: end.timeIntervalSince(start),
                         meters: gps.points.count >= 2 ? gps.meters : nil, effort: effort, source: .gps, route: gps.points)
        } else {
            guard let amount = Double(minutes.replacingOccurrences(of: ",", with: ".")), amount > 0, amount <= 10080 else {
                error = "Enter a duration greater than zero and no longer than a week."; return
            }
            let value = Double(distance.replacingOccurrences(of: ",", with: "."))
            guard distance.isEmpty || (value.map { $0.isFinite && $0 > 0 && $0 <= 10000 } ?? false) else {
                error = "Enter a positive distance or leave it blank."; return
            }
            item = .init(kind: kind, name: name, start: finish.addingTimeInterval(-60 * amount), duration: 60 * amount,
                         meters: value.map { $0 * (metric ? 1000 : 1609.344) }, effort: effort)
        }
        guard item.isValid else { error = "The recording is too short to save."; return }
        if store.update({ _ = $0.activity.insert(item) }) {
            AppSoundEngine.shared.play(.activityLogged, prefs: store.data.preferences.audioCoach)
            dismiss()
        }
    }
}

struct ActivityRoutePlot: View {
    let points: [RouteFix]
    var body: some View {
        Canvas { context, size in
            guard let origin = points.first else { return }
            let positions = points.map { point in
                let delta = point.longitude - origin.longitude
                let wrapped = delta > 180 ? delta - 360 : (delta < -180 ? delta + 360 : delta)
                return CGPoint(x: wrapped * cos(origin.latitude * .pi / 180), y: origin.latitude - point.latitude)
            }
            let xs = positions.map(\.x), ys = positions.map(\.y)
            let x0 = xs.min() ?? 0, y0 = ys.min() ?? 0
            let width = max(0.00001, (xs.max() ?? 0) - x0), height = max(0.00001, (ys.max() ?? 0) - y0)
            let scale = min((size.width - 24) / width, (size.height - 24) / height)
            let actual = positions.map { CGPoint(x: ($0.x - x0) * scale + (size.width - width * scale) / 2,
                                                  y: ($0.y - y0) * scale + (size.height - height * scale) / 2) }
            var path = Path()
            path.addLines(actual)
            context.stroke(path, with: .color(.teal), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            if let start = actual.first, let end = actual.last {
                for (point, color) in [(start, Color.green), (end, Color.orange)] {
                    context.fill(Path(ellipseIn: CGRect(x: point.x-4, y: point.y-4, width: 8, height: 8)), with: .color(color))
                }
            }
        }.background(.teal.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .accessibilityLabel("GPS route plot, \(points.count) location fixes")
    }
}
