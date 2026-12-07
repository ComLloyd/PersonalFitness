import SwiftUI
import Charts
import FitnessCore

/// Unified Body Metrics, Weekly Hypertrophy Set Targets, and Personal Records Wall.
struct BodyMetricsAndPRsView: View {
    @EnvironmentObject var store: AppStore
    @State private var showingLogSheet = false

    private var metric: Bool { store.data.preferences.metric }
    private var weightUnit: String { metric ? "kg" : "lb" }
    private var lengthUnit: String { metric ? "cm" : "in" }

    var body: some View {
        let activity = store.data.activity
        let training = store.data.training
        let now = Date()
        let stats = BodyAnalytics.analyze(training, asOf: now)
        let prs = training.personalRecordsWall(limit: 10)
        let milestones = FitnessMilestone.evaluate(training: training, activity: activity, nutrition: store.data.nutrition, now: now)
        let weightedEntries = activity.bodyMeasurements.filter { $0.weightKg != nil }.sorted { $0.date < $1.date }

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                bodyWeightCard(activity: activity, entries: weightedEntries, now: now)
                NavigationLink { WeeklyReportView() } label: {
                    HStack(spacing: 12) {
                        WorkoutIconTile(symbol: "chart.line.uptrend.xyaxis", size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Weekly Report & Monthly Challenges")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text("Compare this week vs. last week & track monthly goals")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .padding(14)
                    .glassCard(cornerRadius: 18)
                }
                .buttonStyle(.plain)
                weeklyVolumeCard(stats: stats)
                prWallCard(prs: prs, training: training)
                milestonesCard(milestones: milestones)
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, Theme.tabBarClearance)
        }
        .darkScreenBackground()
        .navigationTitle("Metrics & PRs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingLogSheet = true
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.mint)
                }
                .accessibilityLabel("Log body measurement")
            }
        }
        .sheet(isPresented: $showingLogSheet) {
            LogBodyMeasurementSheet(metric: metric)
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
        }
    }

    // MARK: - Body Weight & Measurements

    private func bodyWeightCard(activity: ActivityState, entries: [BodyMeasurementEntry], now: Date) -> some View {
        let latestKg = activity.latestBodyWeightKg
        let deltaKg = activity.bodyWeightDeltaKg(days: 30, asOf: now)

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("BODY WEIGHT & METRICS")
                        .font(.caption2.weight(.bold))
                        .tracking(0.9)
                        .foregroundStyle(Theme.mint)
                    if let kg = latestKg {
                        let shown = metric ? kg : kg / 0.45359237
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(shown.formatted(.number.precision(.fractionLength(1))))
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(Theme.textPrimary)
                            Text(weightUnit)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                            if let d = deltaKg {
                                let deltaShown = metric ? d : d / 0.45359237
                                let sign = deltaShown > 0 ? "+" : ""
                                Text("\(sign)\(deltaShown.formatted(.number.precision(.fractionLength(1)))) \(weightUnit) (30d)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.mint)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Theme.mintTint))
                            }
                        }
                    } else {
                        Text("No weigh-ins yet")
                            .font(.headline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
                Button {
                    showingLogSheet = true
                } label: {
                    Text("+ Log")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)
            }

            if entries.count >= 2 {
                Chart(entries.suffix(14)) { entry in
                    let val = metric ? (entry.weightKg ?? 0) : ((entry.weightKg ?? 0) / 0.45359237)
                    AreaMark(
                        x: .value("Date", entry.date),
                        y: .value("Weight", val)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(LinearGradient(colors: [Theme.mint.opacity(0.32), Color.clear], startPoint: .top, endPoint: .bottom))

                    LineMark(
                        x: .value("Date", entry.date),
                        y: .value("Weight", val)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(Theme.mint)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                        AxisValueLabel().foregroundStyle(Theme.textTertiary)
                    }
                }
                .frame(height: 130)
            }

            if let last = activity.bodyMeasurements.last,
               last.bodyFatPercent != nil || last.waistCm != nil || last.chestCm != nil || last.armCm != nil {
                HStack(spacing: 10) {
                    if let bf = last.bodyFatPercent {
                        miniMetric("Body Fat", "\(bf.formatted(.number.precision(.fractionLength(1))))%")
                    }
                    if let waist = last.waistCm {
                        let w = metric ? waist : waist / 2.54
                        miniMetric("Waist", "\(w.formatted(.number.precision(.fractionLength(1)))) \(lengthUnit)")
                    }
                    if let chest = last.chestCm {
                        let c = metric ? chest : chest / 2.54
                        miniMetric("Chest", "\(c.formatted(.number.precision(.fractionLength(1)))) \(lengthUnit)")
                    }
                    if let arm = last.armCm {
                        let a = metric ? arm : arm / 2.54
                        miniMetric("Arms", "\(a.formatted(.number.precision(.fractionLength(1)))) \(lengthUnit)")
                    }
                }
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 20, highlighted: true)
    }

    private func miniMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
    }

    // MARK: - Weekly Hypertrophy Muscle Volume (7 Days)

    private func weeklyVolumeCard(stats: [String: MuscleEstimate]) -> some View {
        let groups: [(key: String, label: String, target: Double)] = [
            ("chest", "Chest", 12),
            ("lats", "Back / Lats", 14),
            ("quadriceps", "Quadriceps", 12),
            ("hamstrings", "Hamstrings", 10),
            ("glutes", "Glutes", 12),
            ("frontDelts", "Shoulders", 10),
            ("biceps", "Biceps", 10),
            ("triceps", "Triceps", 10),
            ("abdominals", "Core", 10)
        ]

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("WEEKLY MUSCLE VOLUME (7D)")
                    .font(.caption2.weight(.bold))
                    .tracking(0.9)
                    .foregroundStyle(Theme.mint)
                Spacer()
                Text("Target 10–14 sets")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }

            ForEach(groups, id: \.key) { g in
                let est = stats[g.key]
                let sets = (est?.direct ?? 0) + (est?.indirect ?? 0) * 0.5
                let fraction = min(1.0, sets / g.target)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(g.label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text("\(sets.formatted(.number.precision(.fractionLength(0...1)))) / \(Int(g.target)) sets")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(sets >= g.target ? Theme.mint : Theme.textSecondary)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule()
                                .fill(sets >= g.target ? Theme.mint : Theme.mint.opacity(0.65))
                                .frame(width: max(sets > 0 ? 6 : 0, geo.size.width * fraction))
                        }
                    }
                    .frame(height: 6)
                }
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 20)
    }

    // MARK: - Personal Records Wall

    private func prWallCard(prs: [ExercisePRSummary], training: TrainingState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("PERSONAL RECORDS WALL")
                    .font(.caption2.weight(.bold))
                    .tracking(0.9)
                    .foregroundStyle(Theme.mint)
                Spacer()
                Text("Est. 1RM · Best Set")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }

            if prs.isEmpty {
                Text("Log your first strength workouts to unlock automatic Personal Records and Estimated 1RM tracking.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(prs) { pr in
                    if let ex = training.exercise(id: pr.exerciseID) {
                        NavigationLink { TrainingExerciseView(exercise: ex) } label: {
                            HStack(spacing: 12) {
                                ExercisePictogram(exercise: ex, size: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(pr.exerciseName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                        .lineLimit(1)
                                    Text("Best: \(TrainingFormat.result(pr.bestSet, metric: metric)) · \(pr.totalSessions) \(pr.totalSessions == 1 ? "session" : "sessions")")
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                if let orm = pr.estimated1RMKg {
                                    let val = metric ? orm : (orm / 0.45359237)
                                    VStack(alignment: .trailing, spacing: 1) {
                                        Text("\(Int(val.rounded())) \(weightUnit)")
                                            .font(.subheadline.weight(.bold).monospacedDigit())
                                            .foregroundStyle(Theme.mint)
                                        Text("EST 1RM")
                                            .font(.system(size: 8.5, weight: .bold))
                                            .foregroundStyle(Theme.textTertiary)
                                    }
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 20)
    }

    // MARK: - Milestones & Awards Grid (Apple Fitness Style)

    private func milestonesCard(milestones: [FitnessMilestone]) -> some View {
        let unlockedCount = milestones.filter(\.isUnlocked).count
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("MILESTONES & AWARDS")
                    .font(.caption2.weight(.bold))
                    .tracking(0.9)
                    .foregroundStyle(Theme.mint)
                Spacer()
                Text("\(unlockedCount)/\(milestones.count) unlocked")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(milestones) { m in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            ZStack {
                                Circle()
                                    .stroke(Color.white.opacity(0.10), lineWidth: 3)
                                    .frame(width: 34, height: 34)
                                Circle()
                                    .trim(from: 0, to: m.progress)
                                    .stroke(Theme.mint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                    .frame(width: 34, height: 34)
                                Image(systemName: m.symbol)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(m.isUnlocked ? Theme.mint : Theme.textTertiary)
                            }
                            Spacer()
                            if m.isUnlocked {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.caption)
                                    .foregroundStyle(Theme.mint)
                            }
                        }

                        Text(m.title)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(m.isUnlocked ? Theme.textPrimary : Theme.textSecondary)
                            .lineLimit(1)
                        Text(m.subtitle)
                            .font(.system(size: 10.5))
                            .foregroundStyle(Theme.textTertiary)
                            .lineLimit(1)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(m.isUnlocked ? Theme.mint.opacity(0.08) : Color.white.opacity(0.03))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(m.isUnlocked ? Theme.mint.opacity(0.35) : Theme.borderSubtle, lineWidth: 1)
                            )
                    )
                }
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 20)
    }
}

// MARK: - Log Body Measurement Sheet

private struct LogBodyMeasurementSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let metric: Bool

    @State private var weightText = ""
    @State private var bodyFatText = ""
    @State private var waistText = ""
    @State private var chestText = ""
    @State private var armText = ""

    private var weightUnit: String { metric ? "kg" : "lb" }
    private var lengthUnit: String { metric ? "cm" : "in" }

    var body: some View {
        NavigationStack {
            Form {
                Section("Primary") {
                    LabeledContent("Body Weight (\(weightUnit))") {
                        TextField(metric ? "75.0" : "165.0", text: $weightText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Body Fat (%)") {
                        TextField("Optional", text: $bodyFatText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Section("Optional Tape Measurements (\(lengthUnit))") {
                    LabeledContent("Waist") {
                        TextField("Optional", text: $waistText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Chest") {
                        TextField("Optional", text: $chestText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Arms") {
                        TextField("Optional", text: $armText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            .darkListStyle()
            .navigationTitle("Log Body Check-In")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let wKg = Double(weightText).map { metric ? $0 : $0 * 0.45359237 }
                        let bf = Double(bodyFatText)
                        let waist = Double(waistText).map { metric ? $0 : $0 * 2.54 }
                        let chest = Double(chestText).map { metric ? $0 : $0 * 2.54 }
                        let arm = Double(armText).map { metric ? $0 : $0 * 2.54 }
                        let entry = BodyMeasurementEntry(
                            date: Date(),
                            weightKg: wKg,
                            bodyFatPercent: bf,
                            waistCm: waist,
                            chestCm: chest,
                            armCm: arm
                        )
                        store.update { _ = $0.activity.logBodyMeasurement(entry) }
                        dismiss()
                    }
                    .disabled(weightText.isEmpty && bodyFatText.isEmpty && waistText.isEmpty && chestText.isEmpty && armText.isEmpty)
                }
            }
        }
    }
}
