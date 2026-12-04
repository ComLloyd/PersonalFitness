import SwiftUI
import Charts
import FitnessCore

private enum BodyMode: String, CaseIterable {
    case recovery = "Estimated recovery", recent = "Recent training", volume = "Weekly set volume", frequency = "Training frequency", intensity = "Relative intensity", progression = "Performance change", levels = "Muscle levels"
    func fraction(_ s: MuscleEstimate, now: Date) -> Double? {
        switch self {
        case .recovery: return s.recoveryPercent.map { Double($0) / 100 }
        case .recent: return s.lastTrained.map { max(0, 1 - now.timeIntervalSince($0) / (7 * 86400)) }
        case .volume: return min(1, (s.direct + s.indirect) / 8)
        case .frequency: return min(1, Double(s.trainingDays) / 5)
        case .intensity: return s.meanEffort.map { $0 / 10 }
        case .progression: return s.progression.map { min(1, max(0, 0.5 + $0 / 100)) }
        case .levels: return min(1, Double(s.level) / 10)
        }
    }
    var range: String {
        switch self {
        case .recovery: return "0–100% estimated recovery"
        case .recent: return "7 days ago to today"
        case .volume: return "0–8+ weighted sets in 7 days"
        case .frequency: return "0–5+ active days in 7 days"
        case .intensity: return "1–10 perceived effort"
        case .progression: return "−50% to +50% first-to-latest change"
        case .levels: return "Level 0–10+ from cumulative weighted sets"
        }
    }
    func color(_ amount: Double?) -> Color {
        guard let a = amount else { return .secondary.opacity(0.18) }
        if self == .recovery { return Color(hue: 0.07 + 0.37 * a, saturation: 0.65, brightness: 0.75) }
        return Color.teal.opacity(0.20 + 0.80 * a)
    }
    func label(_ s: MuscleEstimate?) -> String {
        guard let s else { return "No history" }
        switch self {
        case .recovery: return s.recoveryPercent.map { "\($0)%" } ?? "—"
        case .recent: return s.lastTrained?.formatted(.dateTime.month(.abbreviated).day()) ?? "—"
        case .volume: return "\(ActivityUnits.number(s.direct + s.indirect)) weighted sets"
        case .frequency: return "\(s.trainingDays) days"
        case .intensity: return s.meanEffort.map { "\(ActivityUnits.number($0)) / 10" } ?? "Unrated"
        case .progression: return s.progression.map { "\(ActivityUnits.number($0))%" } ?? "Needs repeat logs"
        case .levels: return "Level \(s.level)"
        }
    }
}

struct BodyView: View {
    @EnvironmentObject var store: AppStore
    @State private var rear = false
    @State private var mode = BodyMode.recovery
    @State private var selected: String?
    var body: some View {
        let now = Date()
        let stats = BodyAnalytics.analyze(store.data.training, asOf: now)
        let patches = ActivityAnatomy.patches(rear: rear)
        let keys = Set(patches.map(\.key)).sorted { (ActivityAnatomy.names[$0] ?? $0) < (ActivityAnatomy.names[$1] ?? $1) }
        List {
            Section {
                Picker("Visualization", selection: $mode) {
                    ForEach(BodyMode.allCases.filter { store.data.preferences.showLevels || $0 != .levels }, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Picker("Anatomical view", selection: $rear) { Text("Front").tag(false); Text("Rear").tag(true) }.pickerStyle(.segmented)
                GeometryReader { proxy in
                    let fit = min(proxy.size.width / 200, proxy.size.height / 430)
                    let dx = (proxy.size.width - 200 * fit) / 2
                    let dy = (proxy.size.height - 430 * fit) / 2
                    Canvas { ctx, _ in
                        ctx.translateBy(x: dx, y: dy)
                        ctx.scaleBy(x: fit, y: fit)
                        ctx.fill(ActivityAnatomy.shell, with: .color(.secondary.opacity(0.10)))
                        ctx.stroke(ActivityAnatomy.shell, with: .color(.secondary.opacity(0.25)), lineWidth: 0.75)
                        for patch in patches {
                            let fraction = stats[patch.key].flatMap { mode.fraction($0, now: now) }
                            ctx.fill(patch.path, with: .color(mode.color(fraction)))
                            ctx.stroke(patch.path, with: .color(.secondary.opacity(0.25)), lineWidth: 0.7)
                        }
                    }.contentShape(Rectangle())
                    .onTapGesture { point in
                        let local = CGPoint(x: (point.x-dx)/fit, y: (point.y-dy)/fit)
                        selected = patches.last(where: { $0.path.contains(local) })?.key
                    }.accessibilityHidden(true)
                }.frame(height: 350)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 3) { ForEach(0..<9, id: \.self) { i in Rectangle().fill(mode.color(Double(i) / 8)).frame(height: 5) } }
                    Text(mode.range).font(.caption)
                    Text("Gray indicates insufficient data. Select a muscle on the map or in the list.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Muscles") {
                ForEach(keys, id: \.self) { key in
                    Button { selected = key } label: {
                        HStack { Text(ActivityAnatomy.names[key] ?? key); Spacer(); Text(mode.label(stats[key])).font(.caption).foregroundStyle(.secondary); Image(systemName: "chevron.right").font(.caption2) }
                    }.foregroundStyle(.primary)
                }
            }
        }.navigationTitle("Body")
        .navigationDestination(item: $selected) { key in MuscleDetail(key: key) }
        .onChange(of: store.data.preferences.showLevels) { _, enabled in
            if !enabled && mode == .levels { mode = .recovery }
        }
    }
}

struct MuscleDetail: View {
    @EnvironmentObject var store: AppStore
    let key: String
    var body: some View {
        let state = store.data.training
        let stats = BodyAnalytics.analyze(state, asOf: .now)[key]
        let exercises = state.exercises.filter { ($0.muscles[key] ?? 0) > 0 }
        List {
            if let s = stats {
                Section("Estimated recovery") {
                    if let percent = s.recoveryPercent { LabeledContent("Recovery", value: "\(percent)%"); ProgressView(value: Double(percent), total: 100).tint(.teal); LabeledContent("Residual fatigue", value: "\(100-percent)%") }
                    if let hours = s.estimatedHours { LabeledContent("Until 90% estimated recovery", value: hours > 0 ? "About \(hours) hr" : "Reached") }
                    Text((s.recoveryPercent ?? 0) < 65 ? "Consider an easier session for this muscle or train another movement today." : "Use your own soreness, energy and movement quality alongside this estimate.").font(.callout)
                }
                Section("Last seven days") {
                    LabeledContent("Direct weighted sets", value: ActivityUnits.number(s.direct))
                    LabeledContent("Indirect weighted sets", value: ActivityUnits.number(s.indirect))
                    LabeledContent("Days trained", value: "\(s.trainingDays)")
                    if let effort = s.meanEffort { LabeledContent("Weighted mean effort", value: "\(ActivityUnits.number(effort)) / 10") }
                }
                Section("Long-term progression") {
                    if let progression = s.progression { LabeledContent("Mean first-to-latest change", value: "\(ActivityUnits.number(progression))%") }
                    if store.data.preferences.showLevels { LabeledContent("Logging level", value: "\(s.level)") }
                    LabeledContent("Cumulative weighted sets", value: ActivityUnits.number(s.lifetime))
                }
                Section("Training history") {
                    let points = s.history.sorted { $0.key < $1.key }
                    Chart(Array(points.suffix(30)), id: \.key) { point in BarMark(x: .value("Date", point.key, unit: .day), y: .value("Weighted sets", point.value)).foregroundStyle(.teal) }.frame(height: 143)
                    ForEach(Array(points.reversed().prefix(8)), id: \.key) { day in NavigationLink { ActivityDayDetail(date: day.key) } label: { LabeledContent(day.key.formatted(date: .abbreviated, time: .omitted), value: "\(ActivityUnits.number(day.value)) sets") } }
                }
            } else { Section { Text("Log a set from an associated exercise to see this muscle’s training history.").foregroundStyle(.secondary) } }
            Section("Associated exercises") {
                ForEach(exercises) { ex in NavigationLink { ActivityExerciseDetail(exercise: ex) } label: {
                    LabeledContent(ex.name, value: ex.primaryMuscles.contains(key) ? "Direct" : "Indirect")
                } }
            }
            Section {
                Text("Each confirmed set is distributed across its contributing muscles. The recovery model discounts earlier work with a 32-hour decay constant. Recovery, fatigue and time estimates are training heuristics. Muscle levels reflect logged work.").font(.footnote).foregroundStyle(.secondary)
            }
        }.navigationTitle(ActivityAnatomy.names[key] ?? key)
    }
}
