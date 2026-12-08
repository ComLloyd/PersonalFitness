import SwiftUI
import Charts
import FitnessCore

private enum BodyMode: String, CaseIterable {
    case recovery = "Recovery"
    case volume = "Volume"
    case intensity = "Intensity"
    case frequency = "Frequency"
    case progression = "Progression"
    case levels = "Levels"

    func fraction(_ s: MuscleEstimate, now: Date) -> Double? {
        switch self {
        case .recovery: return s.recoveryPercent.map { Double($0) / 100 }
        case .volume: return min(1, (s.direct + s.indirect) / 8)
        case .frequency: return min(1, Double(s.trainingDays) / 5)
        case .intensity: return s.meanEffort.map { $0 / 10 }
        case .progression: return s.progression.map { min(1, max(0, 0.5 + $0 / 100)) }
        case .levels: return min(1, Double(s.level) / 10)
        }
    }

    var legendRange: String {
        switch self {
        case .recovery: return "Fatigued → 100% est. recovery"
        case .volume: return "0 → 8+ weighted sets (7d)"
        case .frequency: return "0 → 5+ days trained (7d)"
        case .intensity: return "1 → 10 mean perceived effort"
        case .progression: return "−50% → +50% performance trend"
        case .levels: return "Level 0 → 10+ logged sets"
        }
    }

    func color(_ amount: Double?) -> Color {
        guard let a = amount else { return Theme.subtleFill }
        if self == .recovery {
            if a < 0.50 { return Color(red: 0.90, green: 0.36, blue: 0.24).opacity(0.85) }
            if a < 0.78 { return Color(red: 0.92, green: 0.68, blue: 0.28).opacity(0.82) }
            return Theme.mint.opacity(0.42 + 0.50 * ((a - 0.78) / 0.22))
        }
        return Theme.mint.opacity(0.22 + 0.72 * a)
    }

    func label(_ s: MuscleEstimate?) -> String {
        guard let s else { return "No history" }
        switch self {
        case .recovery: return s.recoveryPercent.map { "\($0)% est." } ?? "—"
        case .volume: return "\(ActivityUnits.number(s.direct + s.indirect)) sets"
        case .frequency: return "\(s.trainingDays) days"
        case .intensity: return s.meanEffort.map { "\(ActivityUnits.number($0)) / 10" } ?? "Unrated"
        case .progression: return s.progression.map { "\(ActivityUnits.number($0))%" } ?? "Needs repeat logs"
        case .levels: return "Level \(s.level)"
        }
    }
}

private enum BodySide: String, CaseIterable {
    case front = "Front"
    case rear = "Rear"
}

struct BodyView: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject var store: AppStore
    var onStartLiveWorkout: () -> Void = {}
    @State private var side = BodySide.front
    @State private var mode = BodyMode.recovery
    @State private var selectedMuscle: String?
    @State private var detailDestination: String?
    @State private var showAllMuscles = false

    private let quickModes: [BodyMode] = [.recovery, .volume, .frequency, .intensity]

    private let volumeGroups: [(label: String, keys: [String], target: Double)] = [
        ("Chest", ["pectorals"], 10),
        ("Back", ["latissimusDorsi", "trapezius", "erectorSpinae"], 12),
        ("Shoulders", ["deltoids"], 10),
        ("Legs", ["quadriceps", "hamstrings", "gluteals", "calves"], 12),
        ("Arms", ["biceps", "triceps", "forearms"], 8),
        ("Core", ["abdominals", "obliques"], 6)
    ]

    var body: some View {
        let now = Date()
        let stats = BodyAnalytics.analyze(store.data.training, asOf: now)
        let rear = side == .rear
        let patches = ActivityAnatomy.patches(rear: rear)
        let latestWeight = store.data.activity.bodyMeasurements
            .filter { $0.weightKg != nil }
            .sorted { $0.date > $1.date }
            .first?.weightKg
        let prCount = store.data.training.personalRecordsWall(limit: 20).count
        let metric = store.data.preferences.metric

        let bodyFill = colorScheme == .dark
            ? Color(red: 0.125, green: 0.095, blue: 0.086)
            : Color(red: 0.922, green: 0.875, blue: 0.847)
        let bodyStroke = colorScheme == .dark
            ? Color.white.opacity(0.18)
            : Color(red: 0.43, green: 0.28, blue: 0.23).opacity(0.32)
        let anatomyLineColor = colorScheme == .dark
            ? Theme.subtleFill
            : Color(red: 0.43, green: 0.28, blue: 0.23).opacity(0.14)

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 155, opacity: 0.55)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Editorial Header: Body + Metrics/PRs + All muscles list
                    HStack(alignment: .center, spacing: 10) {
                        Text("Body")
                            .font(.system(size: 36, weight: .bold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        NavigationLink {
                            BodyMetricsAndPRsView()
                        } label: {
                            EditorialIconButton(symbol: "trophy")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Body metrics and personal records")

                        Button {
                            showAllMuscles = true
                        } label: {
                            EditorialIconButton(symbol: "list.bullet")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("All muscles list")
                    }
                    .padding(.top, 10)

                    SegmentedGlassControl(selection: $side) { $0.rawValue }

                    // Mode Switcher Pills (Recovery, Volume, Frequency, Intensity)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickModes, id: \.self) { m in
                                let active = mode == m
                                Button {
                                    withAnimation(.easeInOut(duration: 0.18)) { mode = m }
                                } label: {
                                    Text(m.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(active ? Theme.onAccent : Theme.textSecondary)
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 7)
                                        .background(
                                            Capsule()
                                                .fill(active ? Theme.mint : Theme.subtleFill)
                                                .overlay(Capsule().strokeBorder(active ? Color.clear : Theme.borderSubtle, lineWidth: 1))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Centerpiece Interactive 2D Anatomical Map
                    ZStack {
                        RadialGradient(
                            colors: [Theme.mint.opacity(0.08), Color.clear],
                            center: .center,
                            startRadius: 12,
                            endRadius: 190
                        )
                        .allowsHitTesting(false)

                        GeometryReader { proxy in
                            let fit = min(proxy.size.width / ActivityAnatomy.viewWidth, proxy.size.height / ActivityAnatomy.viewHeight)
                            let dx = (proxy.size.width - ActivityAnatomy.viewWidth * fit) / 2
                            let dy = (proxy.size.height - ActivityAnatomy.viewHeight * fit) / 2

                            Canvas { ctx, _ in
                                ctx.translateBy(x: dx, y: dy)
                                ctx.scaleBy(x: fit, y: fit)

                                ctx.fill(ActivityAnatomy.bodyContour, with: .color(bodyFill))
                                ctx.stroke(ActivityAnatomy.bodyContour, with: .color(bodyStroke), lineWidth: 1.0)
                                ctx.fill(ActivityAnatomy.headContour, with: .color(bodyFill))
                                ctx.stroke(ActivityAnatomy.headContour, with: .color(bodyStroke), lineWidth: 1.0)
                                ctx.stroke(ActivityAnatomy.anatomicalLines(rear: rear), with: .color(anatomyLineColor), lineWidth: 0.6)

                                for patch in patches {
                                    let isSelected = selectedMuscle == patch.key
                                    let fraction = stats[patch.key].flatMap { mode.fraction($0, now: now) }
                                    let fill = isSelected ? Theme.mint.opacity(0.95) : mode.color(fraction)
                                    ctx.fill(patch.path, with: .color(fill))
                                    ctx.stroke(
                                        patch.path,
                                        with: .color(isSelected ? Theme.textPrimary : bodyStroke),
                                        lineWidth: isSelected ? 1.5 : 0.7
                                    )
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { point in
                                let local = CGPoint(x: (point.x - dx) / fit, y: (point.y - dy) / fit)
                                if let hit = patches.last(where: { $0.path.contains(local) })?.key {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        selectedMuscle = hit
                                    }
                                }
                            }
                            .accessibilityHidden(true)
                        }
                        .id(side)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    }
                    .frame(height: 360)
                    .sensoryFeedback(.selection, trigger: selectedMuscle)

                    // Compact scale legend
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 4) {
                            ForEach(0..<9, id: \.self) { i in
                                RoundedRectangle(cornerRadius: 2.5)
                                    .fill(mode.color(Double(i) / 8.0))
                                    .frame(height: 5)
                            }
                        }
                        HStack {
                            Text(mode.legendRange)
                            Spacer()
                            Text("Tap any muscle")
                        }
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    }

                    // Inline Selected Muscle Action Panel
                    if let key = selectedMuscle {
                        selectedMusclePanel(key: key, estimate: stats[key])
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    EditorialHairline()
                        .padding(.vertical, 2)

                    // Weekly Muscle Volume Breakdown (Zero Dead Space — Useful from Day 1)
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            EditorialSectionKicker(title: "Weekly Muscle Volume")
                            Spacer()
                            Text("7-day target")
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                        }

                        VStack(spacing: 12) {
                            ForEach(volumeGroups, id: \.label) { group in
                                let sets = group.keys.reduce(0.0) { sum, k in
                                    sum + (stats[k].map { $0.direct + $0.indirect } ?? 0)
                                }
                                let pct = min(1.0, sets / group.target)
                                let avgRecovery = group.keys.compactMap { stats[$0]?.recoveryPercent }
                                let recText = avgRecovery.isEmpty ? "Ready" : "\(avgRecovery.min() ?? 100)%"

                                Button {
                                    if let firstKey = group.keys.first {
                                        detailDestination = firstKey
                                    }
                                } label: {
                                    VStack(spacing: 6) {
                                        HStack {
                                            Text(group.label)
                                                .font(.system(size: 16, weight: .semibold, design: .serif))
                                                .foregroundStyle(Theme.textPrimary)
                                            Spacer()
                                            Text("\(Int(sets.rounded())) / \(Int(group.target)) sets")
                                                .font(.caption.weight(.medium).monospacedDigit())
                                                .foregroundStyle(Theme.textSecondary)
                                            Text(recText)
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(Theme.mint)
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(Capsule().fill(Theme.mintTint))
                                        }

                                        GeometryReader { bar in
                                            ZStack(alignment: .leading) {
                                                Capsule().fill(Theme.subtleFill)
                                                Capsule()
                                                    .fill(Theme.accentGradient)
                                                    .frame(width: max(pct > 0 ? 8 : 0, bar.size.width * pct))
                                            }
                                        }
                                        .frame(height: 5)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    EditorialHairline()
                        .padding(.vertical, 2)

                    // Body Weight & PRs Snapshot
                    NavigationLink {
                        BodyMetricsAndPRsView()
                    } label: {
                        HStack(spacing: 14) {
                            WorkoutIconTile(symbol: "scalemass.fill", size: 44)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Body Metrics & PR Wall")
                                    .font(.system(size: 17, weight: .semibold, design: .serif))
                                    .foregroundStyle(Theme.textPrimary)
                                let weightDesc: String = {
                                    guard let w = latestWeight else { return "Log weight & measurements" }
                                    let val = metric ? w : w * 2.20462262
                                    return "\(val.formatted(.number.precision(.fractionLength(1)))) \(metric ? "kg" : "lb") · \(prCount) PRs tracked"
                                }()
                                Text(weightDesc)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .padding(14)
                        .glassCard(cornerRadius: 18)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, Theme.tabBarClearance + 20)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $detailDestination) { key in
            MuscleDetail(key: key)
        }
        .sheet(isPresented: $showAllMuscles) {
            NavigationStack {
                let keys = Array(ActivityAnatomy.names.keys).sorted { (ActivityAnatomy.names[$0] ?? $0) < (ActivityAnatomy.names[$1] ?? $1) }
                List {
                    ForEach(keys, id: \.self) { key in
                        Button {
                            showAllMuscles = false
                            selectedMuscle = key
                            detailDestination = key
                        } label: {
                            HStack {
                                Text(ActivityAnatomy.names[key] ?? key)
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer()
                                Text(mode.label(stats[key]))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                }
                .darkListStyle()
                .navigationTitle("All Muscles")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { showAllMuscles = false } }
                }
            }
            .tint(Theme.mint)
        }
        .onChange(of: store.data.preferences.showLevels) { _, enabled in
            if !enabled && mode == .levels { mode = .recovery }
        }
    }

    private func selectedMusclePanel(key: String, estimate: MuscleEstimate?) -> some View {
        let exercises = store.data.training.exercises.filter { ($0.muscles[key] ?? 0) > 0 }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(ActivityAnatomy.names[key] ?? key)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Text(estimate == nil ? "No logged sets yet" : "Estimated recovery & 7-day load")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                if let pct = estimate?.recoveryPercent {
                    Text("\(pct)%")
                        .font(.title3.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.readinessColor(pct))
                }
            }

            if let s = estimate {
                HStack(spacing: 10) {
                    miniStat("Direct sets", ActivityUnits.number(s.direct))
                    miniStat("Indirect sets", ActivityUnits.number(s.indirect))
                    miniStat("To 90%", (s.estimatedHours ?? 0) > 0 ? "~\(s.estimatedHours ?? 0)h" : "Ready")
                }
            }

            if !exercises.isEmpty {
                let topNames = exercises.prefix(3).map(\.name).joined(separator: " · ")
                Text("Exercises: \(topNames)")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }

            HStack(spacing: 10) {
                let needsRest = (estimate?.recoveryPercent ?? 100) < 60
                Button {
                    let focus = adaptiveFocus(for: key, needsRest: needsRest)
                    var started = false
                    store.update {
                        started = $0.training.startAdaptiveSession(
                            focus: focus,
                            minutes: needsRest ? 12 : min(30, $0.training.profile.maxMinutes),
                            forceReplaceActive: $0.training.isStaleActive()
                        )
                    }
                    if started { onStartLiveWorkout() }
                } label: {
                    Label(needsRest ? "12m Recovery" : "Train Now", systemImage: needsRest ? "leaf.fill" : "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)

                Button {
                    detailDestination = key
                } label: {
                    Text("Analytics")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 20, highlighted: true)
    }

    private func adaptiveFocus(for muscleKey: String, needsRest: Bool) -> AdaptiveFocus {
        if needsRest { return .mobility }
        switch muscleKey {
        case "chest", "frontDelts", "sideDelts", "rearDelts", "biceps", "triceps", "forearms", "lats", "traps", "rhomboids":
            return .upper
        case "quadriceps", "hamstrings", "glutes", "calves", "tibialis", "hipFlexors", "adductors", "abductors":
            return .lower
        case "abdominals", "obliques", "spinalErectors":
            return .core
        default:
            return .fullBody
        }
    }

    private func miniStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.subtleFill))
    }
}

struct MuscleDetail: View {
    @EnvironmentObject var store: AppStore
    let key: String

    var body: some View {
        let state = store.data.training
        let stats = BodyAnalytics.analyze(state, asOf: .now)[key]
        let exercises = state.exercises.filter { ($0.muscles[key] ?? 0) > 0 }

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                if let s = stats {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Estimated recovery")
                                .font(.headline)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            if let pct = s.recoveryPercent {
                                Text("\(pct)%")
                                    .font(.title2.weight(.bold))
                                    .foregroundStyle(Theme.readinessColor(pct))
                            }
                        }
                        if let pct = s.recoveryPercent {
                            ProgressView(value: Double(pct), total: 100)
                                .tint(Theme.readinessColor(pct))
                        }
                        HStack(spacing: 12) {
                            detailMetric("Direct (7d)", "\(ActivityUnits.number(s.direct)) sets")
                            detailMetric("Indirect (7d)", "\(ActivityUnits.number(s.indirect)) sets")
                            detailMetric("Days (7d)", "\(s.trainingDays)")
                        }
                        if let hours = s.estimatedHours {
                            Text(hours > 0 ? "Estimated ~\(hours) hr until 90% model recovery." : "Model recovery estimate has reached 90%+.")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .padding(16)
                    .glassCard(cornerRadius: 20, highlighted: true)

                    let points = s.history.sorted { $0.key < $1.key }
                    if !points.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Weighted Set History")
                                .font(.headline)
                                .foregroundStyle(Theme.textPrimary)
                            Chart(Array(points.suffix(30)), id: \.key) { point in
                                BarMark(
                                    x: .value("Date", point.key, unit: .day),
                                    y: .value("Weighted sets", point.value)
                                )
                                .foregroundStyle(Theme.mint)
                                .cornerRadius(4)
                            }
                            .frame(height: 150)

                            if let prog = s.progression {
                                LabeledContent("Mean first-to-latest trend", value: "\(ActivityUnits.number(prog))%")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            if store.data.preferences.showLevels {
                                LabeledContent("Logging level (cumulative sets)", value: "Level \(s.level) · \(ActivityUnits.number(s.lifetime)) sets")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .padding(16)
                        .glassCard(cornerRadius: 20)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("No history yet")
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("Confirm a set from any associated exercise below to start tracking recovery and volume estimates for this muscle.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(cornerRadius: 20)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("ASSOCIATED EXERCISES")
                        .font(.caption.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.leading, 4)

                    ForEach(exercises) { ex in
                        NavigationLink { TrainingExerciseView(exercise: ex) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(ex.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("\(ex.primaryMuscles.contains(key) ? "Direct" : "Indirect") · \((ex.muscles[key] ?? 0).formatted(.percent.precision(.fractionLength(0)))) weight")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            .padding(14)
                            .glassCard(cornerRadius: 16)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("Each confirmed set is distributed across its contributing muscles using an exponential 32-hour decay estimate. Recovery percentages, fatigue, and levels are illustrative training heuristics—not physiological measurements.")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, Theme.tabBarClearance)
        }
        .darkScreenBackground()
        .navigationTitle(ActivityAnatomy.names[key] ?? key)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func detailMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption2).foregroundStyle(Theme.textTertiary)
            Text(value).font(.subheadline.weight(.bold)).foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.subtleFill))
    }
}
