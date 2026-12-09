import SwiftUI
import FitnessCore

/// Browseable Workout Discovery & Library Hub — accessible from Today & Plan without adding a 6th tab.
struct WorkoutLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: AppStore
    var onStartLive: () -> Void = {}

    @State private var selectedCategory: WorkoutCategory = .all
    @State private var durationFilter: WorkoutDurationFilter = .any
    @State private var difficultyFilter: TrainingExperience? = nil
    @State private var bodyweightOnly = false
    @State private var favoritesOnly = false
    @State private var search = ""
    @State private var previewTemplate: WorkoutTemplate?
    @State private var pendingTemplate: WorkoutTemplate?
    @State private var confirmReplace = false
    @State private var showPrograms = false
    @State private var showWeeklyPlan = false
    @State private var showBodyMap = false
    @State private var showCoach = false
    @State private var showEquipment = false
    @State private var showIntervalTimer = false
    @State private var showHistory = false

    private let featuredCategories: [WorkoutCategory] = [
        .all, .fatLoss, .fullBody, .upper, .lower, .push, .pull, .core,
        .strength, .hypertrophy, .athletic, .calisthenics,
        .cardio, .running, .walking, .cycling,
        .mobility, .flexibility, .warmup, .cooldown, .recovery,
        .bodyweight, .home, .gym, .short
    ]

    var body: some View {
        let favorites = store.data.preferences.favoriteTemplateIDs
        let filtered = WorkoutCatalog.filter(
            category: selectedCategory,
            duration: durationFilter,
            difficulty: difficultyFilter,
            bodyweightOnly: bodyweightOnly,
            favoritesOnly: favoritesOnly,
            favoriteIDs: favorites,
            query: search
        )

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 175, tintOpacity: 0.25)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    // Editorial top bar matching Today & Settings
                    ZStack {
                        HStack {
                            Button { dismiss() } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Theme.mint)
                                    .frame(width: 40, height: 40)
                                    .background(
                                        Circle()
                                            .fill(Theme.surface.opacity(0.85))
                                            .overlay(Circle().strokeBorder(Theme.border, lineWidth: 1))
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Back to Today")
                            Spacer()
                        }

                        Text("Workouts")
                            .font(.system(size: 24, weight: .bold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .padding(.top, 8)

                    // Quick Launch Hub (Freestyle, Weekly Plan, Body Map, AI Coach, My Gear, Programs, HIIT, History)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            quickToolPill(icon: "plus.circle.fill", title: "Empty Workout", accented: true) {
                                store.update { _ = $0.training.startEmptyWorkout(title: "Freestyle Workout") }
                                onStartLive()
                            }
                            quickToolPill(icon: "calendar", title: "Weekly Plan", accented: false) {
                                showWeeklyPlan = true
                            }
                            quickToolPill(icon: "figure.stand", title: "Body Map", accented: false) {
                                showBodyMap = true
                            }
                            quickToolPill(icon: "sparkles", title: "AI Coach", accented: false) {
                                showCoach = true
                            }
                            quickToolPill(icon: "dumbbell", title: "My Gear", accented: false) {
                                showEquipment = true
                            }
                            quickToolPill(icon: "flag.checkered", title: "Programs", accented: false) {
                                showPrograms = true
                            }
                            quickToolPill(icon: "timer", title: "HIIT Timer", accented: false) {
                                showIntervalTimer = true
                            }
                            quickToolPill(icon: "clock.arrow.circlepath", title: "History", accented: false) {
                                showHistory = true
                            }
                        }
                    }

                    // Search bar
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(Theme.mint)
                        TextField("Search workouts, goals, or styles...", text: $search)
                            .font(.system(size: 15, weight: .regular, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                        if !search.isEmpty {
                            Button { search = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        Capsule()
                            .fill(Theme.surface.opacity(0.88))
                            .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1))
                    )

                    // Category chips
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(featuredCategories) { cat in
                                let active = selectedCategory == cat
                                Button {
                                    withAnimation(.easeInOut(duration: 0.16)) { selectedCategory = cat }
                                } label: {
                                    Text(cat.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(active ? Theme.onAccent : Theme.textSecondary)
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 8)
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

                // Compact Filter Row (Favorites, Duration, Difficulty, Bodyweight)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterTogglePill(
                            title: "Favorites",
                            icon: favoritesOnly ? "heart.fill" : "heart",
                            active: favoritesOnly
                        ) {
                            favoritesOnly.toggle()
                        }

                        filterTogglePill(
                            title: "Bodyweight",
                            icon: "figure.stand",
                            active: bodyweightOnly
                        ) {
                            bodyweightOnly.toggle()
                        }

                        Menu {
                            ForEach(WorkoutDurationFilter.allCases) { d in
                                Button {
                                    durationFilter = d
                                } label: {
                                    if durationFilter == d { Label(d.rawValue, systemImage: "checkmark") }
                                    else { Text(d.rawValue) }
                                }
                            }
                        } label: {
                            filterMenuLabel(title: durationFilter == .any ? "Duration" : durationFilter.rawValue, active: durationFilter != .any)
                        }

                        Menu {
                            Button("Any level") { difficultyFilter = nil }
                            ForEach(TrainingExperience.allCases, id: \.self) { level in
                                Button {
                                    difficultyFilter = level
                                } label: {
                                    if difficultyFilter == level { Label(level.rawValue, systemImage: "checkmark") }
                                    else { Text(level.rawValue) }
                                }
                            }
                        } label: {
                            filterMenuLabel(title: difficultyFilter?.rawValue ?? "Level", active: difficultyFilter != nil)
                        }
                    }
                }

                // Results count
                Text("\(filtered.count) \(filtered.count == 1 ? "WORKOUT" : "WORKOUTS")")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.leading, 4)

                if filtered.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.title2)
                            .foregroundStyle(Theme.textTertiary)
                        Text("No matching workouts")
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Button("Clear filters") {
                            selectedCategory = .all
                            durationFilter = .any
                            difficultyFilter = nil
                            bodyweightOnly = false
                            favoritesOnly = false
                            search = ""
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                    .glassCard(cornerRadius: 20)
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(filtered) { template in
                            templateCard(template, isFavorite: favorites.contains(template.id))
                        }
                    }
                }
            }
                .padding(.horizontal, 18)
                .padding(.bottom, Theme.tabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $previewTemplate) { template in
            WorkoutTemplateDetailView(template: template, onStartLive: onStartLive)
        }
        .navigationDestination(isPresented: $showWeeklyPlan) {
            TrainingView(onStartLive: onStartLive, onAskCoach: { showCoach = true })
                .darkScreenBackground()
                .navigationTitle("Weekly Plan")
                .navigationBarTitleDisplayMode(.inline)
        }
        .navigationDestination(isPresented: $showBodyMap) {
            BodyView(onStartLiveWorkout: onStartLive)
        }
        .navigationDestination(isPresented: $showCoach) {
            CoachView(onStartLive: onStartLive)
                .darkScreenBackground()
                .navigationTitle("AI Coach")
                .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(isPresented: $showEquipment) {
            EquipmentPickerSheet()
                .tint(Theme.mint)
        }
        .navigationDestination(isPresented: $showPrograms) {
            ProgramsHubView()
        }
        .navigationDestination(isPresented: $showHistory) {
            WorkoutHistoryView()
        }
        .sheet(isPresented: $showIntervalTimer) {
            IntervalTimerView()
                .tint(Theme.mint)
        }
        .confirmationDialog("Replace your current active workout?", isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("Discard previous & start this", role: .destructive) {
                if let template = pendingTemplate {
                    var ok = false
                    store.update { ok = $0.training.startTemplate(template, forceReplaceActive: true) }
                    pendingTemplate = nil
                    if ok { onStartLive() }
                }
            }
            Button("Resume current workout") {
                pendingTemplate = nil
                onStartLive()
            }
        }
    }

    private func quickToolPill(icon: String, title: String, accented: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(accented ? Theme.onAccent : Theme.textPrimary)
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(
                Capsule()
                    .fill(accented ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Theme.surface.opacity(0.88)))
                    .overlay(Capsule().strokeBorder(accented ? Color.clear : Theme.border, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    private func templateCard(_ template: WorkoutTemplate, isFavorite: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                WorkoutIconTile(symbol: template.symbol, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(template.title)
                        .font(.system(size: 18, weight: .semibold, design: .serif))
                        .foregroundStyle(Theme.textPrimary)
                    Text(template.subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 4)
                Button {
                    store.update { state in
                        if state.preferences.favoriteTemplateIDs.contains(template.id) {
                            state.preferences.favoriteTemplateIDs.remove(template.id)
                        } else {
                            state.preferences.favoriteTemplateIDs.insert(template.id)
                        }
                    }
                } label: {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isFavorite ? Theme.mint : Theme.textTertiary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isFavorite ? "Remove from favorites" : "Add to favorites")
            }

            HStack(spacing: 12) {
                Label("\(template.minutes) min", systemImage: "clock")
                Label("\(template.exerciseIDs.count) exercises", systemImage: "list.bullet")
                Label(template.equipment.isEmpty ? "Bodyweight" : template.equipment.map(\.rawValue).joined(separator: ", "), systemImage: "dumbbell")
                    .lineLimit(1)
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(Theme.textSecondary)

            HStack(spacing: 10) {
                Text(template.difficulty.rawValue)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.mintTint))

                Spacer()

                Button {
                    previewTemplate = template
                } label: {
                    Text("Preview")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)

                Button {
                    var ok = false
                    store.update { ok = $0.training.startTemplate(template) }
                    if ok {
                        onStartLive()
                    } else if store.data.training.active != nil {
                        pendingTemplate = template
                        confirmReplace = true
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                            .font(.caption2)
                        Text("Start")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.accentGradient))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 20)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            previewTemplate = template
        }
    }

    private func filterTogglePill(title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
                Text(title)
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(active ? Theme.onAccent : Theme.textSecondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(active ? Theme.mint : Theme.subtleFill)
                    .overlay(Capsule().strokeBorder(active ? Color.clear : Theme.borderSubtle, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    private func filterMenuLabel(title: String, active: Bool) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
        }
        .foregroundStyle(active ? Theme.mint : Theme.textSecondary)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            Capsule()
                .fill(active ? Theme.mintTint : Theme.subtleFill)
                .overlay(Capsule().strokeBorder(active ? Theme.mint.opacity(0.4) : Theme.borderSubtle, lineWidth: 1))
        )
    }
}

/// Full Workout Preview screen for any template in the 300+ Workout Library.
struct WorkoutTemplateDetailView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let template: WorkoutTemplate
    var onStartLive: () -> Void = {}

    @State private var preset: LiveIntensityPreset = .normal
    @State private var confirmReplace = false

    private var metric: Bool { store.data.preferences.metric }

    var body: some View {
        let state = store.data.training
        let items = state.previewPrescriptions(for: template, preset: preset)
        let totalSets = items.reduce(0) { $0 + $1.sets }
        let muscles = Array(Set(items.compactMap { state.exercise(id: $0.exerciseID) }.flatMap(\.primaryMuscles))).sorted()

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 190, tintOpacity: 0.25)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Theme.mint)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(Theme.surface.opacity(0.85)).overlay(Circle().strokeBorder(Theme.border, lineWidth: 1)))
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Menu {
                            ForEach(LiveIntensityPreset.allCases) { p in
                                Button { preset = p } label: {
                                    if preset == p { Label("Intensity: \(p.rawValue)", systemImage: "checkmark") }
                                    else { Text("Intensity: \(p.rawValue)") }
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(preset.rawValue)
                                    .font(.caption.weight(.semibold))
                                Image(systemName: "slider.horizontal.3")
                                    .font(.caption)
                            }
                            .foregroundStyle(Theme.mint)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Theme.surface.opacity(0.85)).overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1)))
                        }
                    }
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(template.difficulty.rawValue.uppercased())
                            .font(.caption.weight(.semibold))
                            .tracking(2.0)
                            .foregroundStyle(Theme.mint)
                        Text(template.title)
                            .font(.system(size: 32, weight: .bold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                        Text(template.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }

                    HStack(spacing: 0) {
                        statItem(icon: "timer", bold: "\(template.minutes)", unit: "min")
                        Rectangle().fill(Theme.border).frame(width: 1, height: 22)
                        statItem(icon: "square.stack.3d.up.fill", bold: "\(totalSets)", unit: "sets")
                        Rectangle().fill(Theme.border).frame(width: 1, height: 22)
                        statItem(icon: "list.bullet", bold: "\(items.count)", unit: "exercises")
                    }
                    .padding(.vertical, 6)

                    if !muscles.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(muscles, id: \.self) { m in
                                    Text(TrainingFormat.muscle(m))
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(Theme.mint)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(Theme.mintTint))
                                }
                            }
                        }
                    }

                    Rectangle()
                        .fill(LinearGradient(colors: [Color.clear, Theme.mint.opacity(0.55), Color.clear], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 1)

                    // Exercise Timeline
                    HStack(alignment: .top, spacing: 14) {
                        Rectangle()
                            .fill(LinearGradient(colors: [Theme.mint.opacity(0.15), Theme.mint.opacity(0.85), Theme.mint.opacity(0.15)], startPoint: .top, endPoint: .bottom))
                            .frame(width: 2)
                            .padding(.vertical, 10)

                        VStack(spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                                if let ex = state.exercise(id: item.exerciseID) {
                                    HStack(spacing: 14) {
                                        NavigationLink { TrainingExerciseView(exercise: ex) } label: {
                                            HStack(spacing: 14) {
                                                ExercisePictogram(exercise: ex, size: 36)
                                                VStack(alignment: .leading, spacing: 3) {
                                                    Text(ex.name)
                                                        .font(.headline.weight(.semibold))
                                                        .foregroundStyle(Theme.textPrimary)
                                                    Text(subtitleFor(item: item, exercise: ex))
                                                        .font(.subheadline)
                                                        .foregroundStyle(Theme.textSecondary)
                                                }
                                            }
                                        }
                                        .buttonStyle(.plain)

                                        Spacer()

                                        Text("\(item.sets) \(item.sets == 1 ? "set" : "sets")")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(Theme.mint)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(Capsule().fill(Theme.mintTint))
                                    }
                                    .padding(.vertical, 13)

                                    if idx < items.count - 1 {
                                        Rectangle().fill(Theme.borderSubtle).frame(height: 0.6)
                                    }
                                }
                            }
                        }
                    }

                    Button {
                        var ok = false
                        store.update { ok = $0.training.startTemplate(template, preset: preset) }
                        if ok {
                            onStartLive()
                        } else if store.data.training.active != nil {
                            confirmReplace = true
                        }
                    } label: {
                        Label("Start Workout", systemImage: "play.fill")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Capsule().fill(Theme.accentGradient))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, Theme.tabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Replace your current active workout?", isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("Discard previous & start this", role: .destructive) {
                var ok = false
                store.update { ok = $0.training.startTemplate(template, preset: preset, forceReplaceActive: true) }
                if ok { onStartLive() }
            }
            Button("Resume current workout") { onStartLive() }
        }
    }

    private func statItem(icon: String, bold: String, unit: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.subheadline).foregroundStyle(Theme.mint)
            Text(bold).font(.subheadline.weight(.bold)).foregroundStyle(Theme.textPrimary)
            Text(unit).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func subtitleFor(item: TrainingPrescription, exercise: TrainingExercise) -> String {
        if item.seconds > 0 {
            return "\(item.seconds) sec · \(item.rest)s rest"
        }
        if exercise.tracking == .loadReps && item.kg > 0 {
            let val = metric ? item.kg : ((item.kg / 0.45359237) / 2.5).rounded() * 2.5
            let u = metric ? "kg" : "lb"
            return "\(item.reps) reps · \(val.formatted(.number.precision(.fractionLength(0...1)))) \(u) · \(item.rest)s rest"
        }
        return "\(item.reps) reps · \(item.rest)s rest"
    }
}
