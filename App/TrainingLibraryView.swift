import SwiftUI
import Charts
import FitnessCore

struct TrainingLibraryView: View {
    @EnvironmentObject var store: AppStore
    @State private var query = ""
    @State private var eligibleOnly = false
    @State private var add = false

    var body: some View {
        let state = store.data.training
        let matches = state.exercises.filter { e in
            (!eligibleOnly || state.eligible(e)) && (query.isEmpty || ([e.name] + e.aliases + [e.movement.rawValue])
                .contains(where: { $0.localizedCaseInsensitiveContains(query) }))
        }.sorted { $0.name < $1.name }

        List {
            Toggle("Available in my plan", isOn: $eligibleOnly)
            ForEach(matches) { e in
                NavigationLink {
                    TrainingExerciseView(exercise: e)
                } label: {
                    HStack(spacing: 12) {
                        WorkoutIconTile(symbol: e.movement.isEndurance ? "figure.run" : (e.movement == .mobility ? "figure.cooldown" : "dumbbell.fill"), size: 36)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(e.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text("\(e.movement.rawValue) · \(e.difficulty.rawValue)")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
            if matches.isEmpty { ContentUnavailableView.search(text: query) }
        }
        .darkListStyle()
        .navigationTitle("Exercise library")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Name, alternative or movement")
        .toolbar { Button { add = true } label: { Label("Create exercise", systemImage: "plus") } }
        .sheet(isPresented: $add) {
            NavigationStack { TrainingCustomView() }
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
        }
    }
}

struct TrainingExerciseView: View {
    @EnvironmentObject var store: AppStore
    let exercise: TrainingExercise

    var body: some View {
        let state = store.data.training
        let metric = store.data.preferences.metric
        let history = state.history.sorted { $0.startedAt > $1.startedAt }
            .filter { $0.sets.contains(where: { $0.exerciseID == exercise.id }) }
        let index = ActivityIndex(training: state, activity: store.data.activity)
        let points = index.performance[exercise.id] ?? []
        let sourceUnit = ActivityIndex.performanceUnit(exercise)
        let unit = ActivityUnits.performanceUnit(sourceUnit, metric: metric)
        let sortedMuscles = exercise.muscles.sorted { $0.value > $1.value }
        let alternatives = state.substitutions(for: exercise.id)

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                // Hero Visual Demonstration Card — live 2-bone IK demo for all 2,100+ exercises
                VStack(alignment: .leading, spacing: 12) {
                    TrainingDemo(exercise: exercise, showControls: true, frameless: true, canvasHeight: 245)
                        .frame(maxWidth: .infinity)

                    if !exercise.aliases.isEmpty {
                        Text("Also known as: " + exercise.aliases.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }

                    // Metadata chips
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            chip(exercise.movement.rawValue, icon: "figure.strengthtraining.functional")
                            chip(exercise.difficulty.rawValue, icon: "chart.bar")
                            chip(exercise.equipment.isEmpty ? "Bodyweight" : exercise.equipment.map(\.rawValue).sorted().joined(separator: ", "), icon: "dumbbell")
                            chip(exercise.tracking.rawValue, icon: "ruler")
                        }
                    }
                }
                .padding(16)
                .glassCard(cornerRadius: 22, highlighted: true)

                // Personal Bests & Est. 1RM Strip
                if state.estimatedOneRepMaxKg(for: exercise.id) != nil || state.bestSet(for: exercise.id) != nil {
                    HStack(spacing: 10) {
                        if let orm = state.estimatedOneRepMaxKg(for: exercise.id) {
                            let val = metric ? orm : (orm / 0.45359237)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("EST. 1RM")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .tracking(0.8)
                                    .foregroundStyle(Theme.mint)
                                Text("\(Int(val.rounded())) \(metric ? "kg" : "lb")")
                                    .font(.headline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(Theme.textPrimary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .glassCard(cornerRadius: 16, highlighted: true)
                        }
                        if let best = state.bestSet(for: exercise.id) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("BEST SET")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .tracking(0.8)
                                    .foregroundStyle(Theme.mint)
                                Text(TrainingFormat.result(best, metric: metric))
                                    .font(.headline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(Theme.textPrimary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .glassCard(cornerRadius: 16, highlighted: true)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("SESSIONS")
                                .font(.system(size: 9.5, weight: .bold))
                                .tracking(0.8)
                                .foregroundStyle(Theme.textSecondary)
                            Text("\(history.count)")
                                .font(.headline.weight(.bold).monospacedDigit())
                                .foregroundStyle(Theme.textPrimary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .glassCard(cornerRadius: 16)
                    }
                }

                // Technique & Common Mistake
                VStack(alignment: .leading, spacing: 12) {
                    Text("HOW TO PERFORM")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.mint)

                    Text(exercise.instructions)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary.opacity(0.92))
                        .lineSpacing(3)

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.emberMid)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Watch for")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.emberBright)
                            Text(exercise.mistake)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.emberDeep.opacity(0.12)))
                }
                .padding(16)
                .glassCard(cornerRadius: 20)

                // Targeted Muscles Visual Bars
                VStack(alignment: .leading, spacing: 10) {
                    Text("TARGETED MUSCLES")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.mint)

                    ForEach(sortedMuscles, id: \.key) { key, weight in
                        let isPrimary = exercise.primaryMuscles.contains(key)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(ActivityAnatomy.names[key] ?? TrainingFormat.muscle(key))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(isPrimary ? "Primary" : "Secondary")
                                    .font(.caption2)
                                    .foregroundStyle(isPrimary ? Theme.mint : Theme.textTertiary)
                                Spacer()
                                Text(weight.formatted(.percent.precision(.fractionLength(0))))
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.white.opacity(0.08))
                                    Capsule()
                                        .fill(isPrimary ? Theme.mint : Theme.mintMuted.opacity(0.65))
                                        .frame(width: max(6, geo.size.width * weight))
                                }
                            }
                            .frame(height: 5)
                        }
                    }
                }
                .padding(16)
                .glassCard(cornerRadius: 20)

                // Performance & Progression
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("PERFORMANCE & RECORDS")
                            .font(.caption2.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.mint)
                        Spacer()
                        if let best = points.max(by: { $0.value < $1.value }) {
                            Label(ActivityUnits.performance(best.value, unit: sourceUnit, metric: metric), systemImage: "medal.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                        }
                    }

                    if !points.isEmpty {
                        Chart(points) { p in
                            LineMark(
                                x: .value("Date", p.date),
                                y: .value(unit, ActivityUnits.performanceValue(p.value, unit: sourceUnit, metric: metric))
                            )
                            .foregroundStyle(Theme.mint)
                            PointMark(
                                x: .value("Date", p.date),
                                y: .value(unit, ActivityUnits.performanceValue(p.value, unit: sourceUnit, metric: metric))
                            )
                            .foregroundStyle(p.isRecord ? Theme.emberBright : Theme.mint)
                        }
                        .frame(height: 145)

                        ForEach(history.prefix(4)) { session in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(session.startedAt, format: .dateTime.month(.abbreviated).day().year())
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.textSecondary)
                                ForEach(session.sets.filter { $0.exerciseID == exercise.id }) { set in
                                    Text(TrainingFormat.result(set, metric: metric))
                                        .font(.caption)
                                        .foregroundStyle(Theme.textPrimary.opacity(0.9))
                                }
                            }
                            .padding(.top, 2)
                        }
                    } else {
                        Text("No confirmed sets logged yet for this exercise.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .padding(16)
                .glassCard(cornerRadius: 20)

                // Plan Preference
                VStack(alignment: .leading, spacing: 10) {
                    Text("PLAN PREFERENCE")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.mint)

                    Picker("Include exercise", selection: Binding(get: {
                        state.profile.excluded.contains(exercise.id) ? 2 : state.profile.preferred.contains(exercise.id) ? 1 : 0
                    }, set: { value in
                        store.update { data in
                            data.training.profile.preferred.remove(exercise.id)
                            data.training.profile.excluded.remove(exercise.id)
                            if value == 1 { data.training.profile.preferred.insert(exercise.id) }
                            if value == 2 { data.training.profile.excluded.insert(exercise.id) }
                            data.refreshPlan(now: Date())
                        }
                    })) {
                        Text("Standard").tag(0)
                        Text("Prefer").tag(1)
                        Text("Avoid").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(16)
                .glassCard(cornerRadius: 20)

                // Substitutions
                if !alternatives.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("COMPATIBLE SUBSTITUTIONS")
                            .font(.caption2.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.mint)

                        ForEach(alternatives.prefix(5)) { alt in
                            NavigationLink { TrainingExerciseView(exercise: alt) } label: {
                                HStack {
                                    Text(alt.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(Theme.textPrimary)
                                    Spacer()
                                    Text(alt.equipment.isEmpty ? "Bodyweight" : alt.equipment.map(\.rawValue).sorted().joined(separator: ", "))
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textTertiary)
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textTertiary)
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                    .glassCard(cornerRadius: 20)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, Theme.tabBarClearance)
        }
        .darkScreenBackground()
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func chip(_ label: String, icon: String) -> some View {
        Label(label, systemImage: icon)
            .font(.caption2.weight(.medium))
            .foregroundStyle(Theme.textPrimary.opacity(0.88))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.white.opacity(0.07)))
    }
}
