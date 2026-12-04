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
        guard let a = amount else { return Color.white.opacity(0.09) }
        if self == .recovery {
            if a < 0.50 { return Color(red: 0.94, green: 0.38, blue: 0.24).opacity(0.85) }
            if a < 0.78 { return Color(red: 0.95, green: 0.74, blue: 0.28).opacity(0.82) }
            return Theme.mint.opacity(0.38 + 0.52 * ((a - 0.78) / 0.22))
        }
        return Theme.mint.opacity(0.18 + 0.78 * a)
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
    @EnvironmentObject var store: AppStore
    var onStartLiveWorkout: () -> Void = {}
    @State private var side = BodySide.front
    @State private var mode = BodyMode.recovery
    @State private var selectedMuscle: String?
    @State private var detailDestination: String?
    @State private var showAllMuscles = false

    var body: some View {
        let now = Date()
        let stats = BodyAnalytics.analyze(store.data.training, asOf: now)
        let rear = side == .rear
        let patches = ActivityAnatomy.patches(rear: rear)
        let availableModes = BodyMode.allCases.filter { store.data.preferences.showLevels || $0 != .levels }

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // Header + Front/Rear switcher
                    HStack(alignment: .center) {
                        Text("Body")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Button {
                            showAllMuscles = true
                        } label: {
                            Image(systemName: "list.bullet")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.mint)
                                .frame(width: 36, height: 36)
                                .background(
                                    Circle()
                                        .fill(Color.white.opacity(0.06))
                                        .overlay(Circle().strokeBorder(Theme.border, lineWidth: 1))
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("All muscles list")
                    }

                    SegmentedGlassControl(selection: $side) { $0.rawValue }

                    // Visualization mode pills
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(availableModes, id: \.self) { m in
                                let active = mode == m
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) { mode = m }
                                } label: {
                                    Text(m.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(active ? Color.black : Theme.textSecondary)
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 7)
                                        .background(
                                            Capsule()
                                                .fill(active ? Theme.mint : Color.white.opacity(0.06))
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
                            colors: [Theme.mint.opacity(0.07), Color.clear],
                            center: .center,
                            startRadius: 10,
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

                                ctx.fill(ActivityAnatomy.bodyContour, with: .color(Color(red: 0.08, green: 0.11, blue: 0.105)))
                                ctx.stroke(ActivityAnatomy.bodyContour, with: .color(Color.white.opacity(0.20)), lineWidth: 1.0)
                                ctx.fill(ActivityAnatomy.headContour, with: .color(Color(red: 0.085, green: 0.115, blue: 0.11)))
                                ctx.stroke(ActivityAnatomy.headContour, with: .color(Color.white.opacity(0.20)), lineWidth: 1.0)
                                ctx.stroke(ActivityAnatomy.anatomicalLines(rear: rear), with: .color(Color.white.opacity(0.08)), lineWidth: 0.6)

                                for patch in patches {
                                    let isSelected = selectedMuscle == patch.key
                                    let fraction = stats[patch.key].flatMap { mode.fraction($0, now: now) }
                                    let fill = isSelected ? Theme.mint.opacity(0.92) : mode.color(fraction)
                                    ctx.fill(patch.path, with: .color(fill))
                                    ctx.stroke(
                                        patch.path,
                                        with: .color(isSelected ? Color.white : Color.white.opacity(0.22)),
                                        lineWidth: isSelected ? 1.5 : 0.7
                                    )
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { point in
                                let local = CGPoint(x: (point.x - dx) / fit, y: (point.y - dy) / fit)
                                if let hit = patches.last(where: { $0.path.contains(local) })?.key {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                        selectedMuscle = (selectedMuscle == hit) ? nil : hit
                                    }
                                }
                            }
                            .accessibilityHidden(true)
                        }
                        .id(side)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    }
                    .frame(height: 395)
                    .sensoryFeedback(.selection, trigger: selectedMuscle)

                    // Compact scale legend
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 3) {
                            ForEach(0..<9, id: \.self) { i in
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(mode.color(Double(i) / 8.0))
                                    .frame(height: 4.5)
                            }
                        }
                        HStack {
                            Text(mode.legendRange)
                            Spacer()
                            Text("Estimates only")
                        }
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.horizontal, 4)

                    // Inline Selected Muscle Detail Panel or Recently Trained Strip
                    if let key = selectedMuscle {
                        selectedMusclePanel(key: key, estimate: stats[key])
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        let recentMuscles = stats
                            .filter { ($0.value.direct + $0.value.indirect) > 0 }
                            .sorted { ($0.value.recoveryPercent ?? 100) < ($1.value.recoveryPercent ?? 100) }
                        if !recentMuscles.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("RECENTLY WORKED")
                                    .font(.caption2.weight(.semibold))
                                    .tracking(0.8)
                                    .foregroundStyle(Theme.textSecondary)
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(Array(recentMuscles.prefix(5)), id: \.key) { item in
                                            Button {
                                                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                                    selectedMuscle = item.key
                                                }
                                            } label: {
                                                HStack(spacing: 6) {
                                                    Circle()
                                                        .fill(mode.color(mode.fraction(item.value, now: now)))
                                                        .frame(width: 7, height: 7)
                                                    Text(ActivityAnatomy.names[item.key] ?? item.key)
                                                        .font(.caption.weight(.semibold))
                                                        .foregroundStyle(Theme.textPrimary)
                                                    if let pct = item.value.recoveryPercent {
                                                        Text("\(pct)%")
                                                            .font(.caption2.weight(.bold).monospacedDigit())
                                                            .foregroundStyle(Theme.readinessColor(pct))
                                                    }
                                                }
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
                                                .background(
                                                    Capsule()
                                                        .fill(Color.white.opacity(0.06))
                                                        .overlay(Capsule().strokeBorder(Theme.borderSubtle, lineWidth: 1))
                                                )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                            .padding(14)
                            .glassCard(cornerRadius: 18)
                        } else {
                            HStack(spacing: 10) {
                                Image(systemName: "hand.tap")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.mint)
                                Text("Tap any muscle group to inspect estimated recovery, weekly volume, and exercises.")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassCard(cornerRadius: 16)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, Theme.tabBarClearance)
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
            .preferredColorScheme(.dark)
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
                        .foregroundStyle(Color.black)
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
                        .background(Capsule().fill(Color.white.opacity(0.08)))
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
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.05)))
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
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
    }
}
