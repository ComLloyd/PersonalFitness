import SwiftUI
import FitnessCore

struct TodayView: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var account: AccountService
    var onOpenProfile: () -> Void
    var onOpenCoach: () -> Void
    var onOpenLiveWorkout: () -> Void

    @State private var searchText = ""
    @State private var selectedPlanDay: TrainingPlanDay?
    @State private var selectedSession: TrainingSession?
    @State private var showWorkoutLibrary = false
    @State private var showEquipmentPicker = false
    @State private var showHealth = false
    @State private var showQuickCheckIn = false
    @State private var pendingTemplate: WorkoutTemplate?
    @State private var confirmReplace = false

    private let calendar = Calendar.current

    var body: some View {
        let now = Date()
        let training = store.data.training
        let today = calendar.startOfDay(for: now)
        let isStaleActive = training.isStaleActive(asOf: now, calendar: calendar)
        let todayActive = isStaleActive ? nil : training.active
        let todayPlan = training.plan.first { calendar.isDate($0.date, inSameDayAs: now) && !$0.items.isEmpty }
        let upcoming = training.plan
            .filter { !$0.items.isEmpty && $0.date > today }
            .sorted { $0.date < $1.date }
        let dailyPlanDay = todayPlan ?? upcoming.first
        let recentSessions = Array(training.history.sorted { $0.startedAt > $1.startedAt }.prefix(4))
        let displayName = resolvedDisplayName

        ZStack {
            Theme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                AtmosphericHeaderBackdrop(height: 215, opacity: 0.85)
                Spacer()
                AtmosphericBottomBackdrop(height: 205, opacity: 0.72)
            }
            .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    // Top bar: 4-square Library button (left) + Name & Mountain Avatar (right)
                    topBar(displayName: displayName)
                        .padding(.top, 8)

                    // Centered Editorial Serif "Today" + Flanked Italic Date
                    VStack(spacing: 6) {
                        Text("Today")
                            .font(.system(size: 42, weight: .bold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)

                        HStack(spacing: 14) {
                            hairlineDash
                            Text(now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                                .font(.system(size: 16, weight: .regular, design: .serif).italic())
                                .foregroundStyle(Theme.textSecondary)
                            hairlineDash
                        }
                    }
                    .padding(.top, 12)

                    // Search Bar Pill ("Search workouts..." + filter button)
                    searchBar
                        .padding(.top, 22)

                    let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !query.isEmpty {
                        liveSearchResults(query: query)
                            .padding(.top, 18)
                    } else {
                        // FROM YOUR PLAN — Daily Hero Workout
                        dailyPlanHero(active: todayActive, day: dailyPlanDay, training: training)
                            .padding(.top, 26)

                        // Recent Workouts (or Upcoming Scheduled Workouts if history is empty)
                        recentOrUpcomingList(recent: recentSessions, upcoming: upcoming, dailyDay: dailyPlanDay, training: training)
                            .padding(.top, 20)

                        // Quick Start Empty Workout (Hevy / Strong staple — open canvas, zero boxes)
                        EditorialHairline()
                            .padding(.top, 14)

                        Button {
                            store.update { _ = $0.training.startEmptyWorkout(title: "Freestyle Workout") }
                            onOpenLiveWorkout()
                        } label: {
                            HStack(spacing: 16) {
                                Image(systemName: "plus")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(Theme.mint)
                                    .frame(width: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Start Empty Workout")
                                        .font(.system(size: 18, weight: .semibold, design: .serif))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("Log any exercises on the fly")
                                        .font(.system(size: 13))
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            .padding(.vertical, 14)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        // Saved Routines (if any)
                        if !training.savedRoutines.isEmpty {
                            VStack(alignment: .leading, spacing: 0) {
                                EditorialSectionKicker(title: "My Routines")
                                    .padding(.top, 16)
                                    .padding(.bottom, 6)

                                ForEach(Array(training.savedRoutines.enumerated()), id: \.element.id) { idx, routine in
                                    HStack(spacing: 16) {
                                        Image(systemName: "bookmark.fill")
                                            .font(.system(size: 16, weight: .medium))
                                            .foregroundStyle(Theme.mint)
                                            .frame(width: 34)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(routine.title)
                                                .font(.system(size: 18, weight: .semibold, design: .serif))
                                                .foregroundStyle(Theme.textPrimary)
                                                .lineLimit(1)
                                            Text("\(routine.exerciseIDs.count) exercises")
                                                .font(.system(size: 13))
                                                .foregroundStyle(Theme.textSecondary)
                                        }
                                        Spacer()
                                        Button {
                                            var ok = false
                                            store.update { ok = $0.training.startRoutine(routine) }
                                            if ok { onOpenLiveWorkout() }
                                        } label: {
                                            Image(systemName: "play.fill")
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(Theme.mint)
                                                .offset(x: 1)
                                                .frame(width: 38, height: 38)
                                                .background(Circle().fill(Theme.mintTint))
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("Start \(routine.title)")
                                    }
                                    .padding(.vertical, 12)

                                    if idx < training.savedRoutines.count - 1 {
                                        EditorialHairline()
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, Theme.tabBarClearance + 24)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $selectedPlanDay) { day in
            TrainingPlanView(day: day, onStartLive: onOpenLiveWorkout)
        }
        .navigationDestination(item: $selectedSession) { session in
            TrainingRecap(session: session)
        }
        .navigationDestination(isPresented: $showWorkoutLibrary) {
            WorkoutLibraryView(onStartLive: onOpenLiveWorkout)
        }
        .navigationDestination(isPresented: $showHealth) {
            ActivityHealthView()
        }
        .sheet(isPresented: $showEquipmentPicker) {
            EquipmentPickerSheet()
                .tint(Theme.mint)
        }
        .sheet(isPresented: $showQuickCheckIn) {
            NavigationStack {
                QuickAdaptiveCheckInSheet {
                    showQuickCheckIn = false
                    showHealth = true
                }
            }
            .presentationDetents([.medium, .large])
            .tint(Theme.mint)
        }
        .confirmationDialog("Replace your current active workout?", isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("Discard previous & start this", role: .destructive) {
                if let t = pendingTemplate {
                    var ok = false
                    store.update { ok = $0.training.startTemplate(t, forceReplaceActive: true) }
                    pendingTemplate = nil
                    if ok { onOpenLiveWorkout() }
                }
            }
            Button("Resume current workout") {
                pendingTemplate = nil
                onOpenLiveWorkout()
            }
        }
        .onAppear {
            if let first = store.data.training.plan.first, first.date < today {
                store.refreshPlan(now: Date())
            }
        }
    }

    // MARK: - Top Bar

    private var resolvedDisplayName: String {
        let custom = store.data.preferences.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { return custom }
        if let raw = account.session?.user.displayName {
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty {
                if name.caseInsensitiveCompare("Personal Athlete") == .orderedSame {
                    return "Athlete"
                }
                return name
            }
        }
        return "Athlete"
    }

    private func topBar(displayName: String) -> some View {
        HStack {
            Button {
                showWorkoutLibrary = true
            } label: {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.mint)
                    .frame(width: 40, height: 40)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Theme.surface.opacity(0.85))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Workout library")

            Spacer()

            Button(action: onOpenProfile) {
                HStack(spacing: 10) {
                    Text(displayName)
                        .font(.system(size: 17, weight: .medium, design: .serif))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .shadow(color: colorScheme == .dark ? Color.black.opacity(0.45) : Theme.bg.opacity(0.85), radius: 6, y: 1)

                    Group {
                        if let data = store.avatarImageData, let uiImage = UIImage(data: data) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Image(colorScheme == .dark ? "MountainDuskDark" : "MountainSunriseLight")
                                .resizable()
                                .scaledToFill()
                        }
                    }
                    .frame(width: 42, height: 42)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(Theme.mint.opacity(0.75), lineWidth: 1.5))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Profile and settings")
        }
    }

    private var hairlineDash: some View {
        LinearGradient(
            colors: [Color.clear, Theme.mint.opacity(0.65), Color.clear],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(width: 46, height: 1)
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.mint)

            TextField("Search workouts...", text: $searchText)
                .font(.system(size: 16, weight: .regular, design: .serif))
                .foregroundStyle(Theme.textPrimary)
                .submitLabel(.search)

            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    showWorkoutLibrary = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Theme.mint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Filter workout library")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(
            Capsule()
                .fill(Theme.surface.opacity(0.86))
                .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1))
        )
    }

    // MARK: - Daily Plan Hero ("FROM YOUR PLAN")

    @ViewBuilder
    private func dailyPlanHero(active: TrainingWorkout?, day: TrainingPlanDay?, training: TrainingState) -> some View {
        if let active {
            planHeroLayout(
                kicker: "IN PROGRESS",
                title: active.title,
                musclesText: "\(active.completedCount) of \(active.targetCount) sets completed",
                minutes: max(1, Int(round(active.elapsed(at: Date()) / 60))),
                intensity: .high,
                playLabel: "Resume workout",
                onBodyTap: onOpenLiveWorkout,
                onPlayTap: onOpenLiveWorkout
            )
        } else if let day {
            let intensity = training.estimatedIntensity(for: day)
            let muscles = topMusclesSubtitle(for: day, in: training)
            planHeroLayout(
                kicker: "FROM YOUR PLAN",
                title: day.title,
                musclesText: muscles,
                minutes: day.minutes,
                intensity: intensity,
                playLabel: "Start workout",
                onBodyTap: { selectedPlanDay = day },
                onPlayTap: {
                    var started = false
                    store.update { started = $0.training.startDay(day, forceReplaceActive: $0.training.isStaleActive()) }
                    if started { onOpenLiveWorkout() } else { selectedPlanDay = day }
                }
            )
        } else {
            planHeroLayout(
                kicker: "ACTIVE RECOVERY",
                title: "Mobility Flow",
                musclesText: "Hips · Shoulders · Spine",
                minutes: 15,
                intensity: .low,
                playLabel: "Start workout",
                onBodyTap: { showWorkoutLibrary = true },
                onPlayTap: {
                    var started = false
                    store.update { started = $0.training.startAdaptiveSession(focus: .mobility, minutes: 15, forceReplaceActive: $0.training.isStaleActive()) }
                    if started { onOpenLiveWorkout() }
                }
            )
        }
    }

    private func planHeroLayout(
        kicker: String,
        title: String,
        musclesText: String,
        minutes: Int,
        intensity: TrainingIntensity,
        playLabel: String,
        onBodyTap: @escaping () -> Void,
        onPlayTap: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(kicker)
                    .font(.system(size: 11.5, weight: .semibold))
                    .tracking(2.0)
                    .foregroundStyle(Theme.mint)
                Spacer()
                Button {
                    showEquipmentPicker = true
                } label: {
                    let gearCount = store.data.training.profile.gear.count
                    HStack(spacing: 4) {
                        Image(systemName: "dumbbell")
                            .font(.system(size: 10, weight: .semibold))
                        Text(gearCount == 0 ? "Set gear" : "\(gearCount) gear")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Select my equipment")
            }

            HStack(alignment: .center, spacing: 16) {
                Button(action: onBodyTap) {
                    HStack(alignment: .center, spacing: 14) {
                        // Signature glowing copper/terracotta vertical accent bar
                        RoundedRectangle(cornerRadius: 2)
                            .fill(
                                LinearGradient(
                                    colors: [Theme.mint.opacity(0.15), Theme.mint, Theme.mint.opacity(0.15)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 3, height: 92)
                            .shadow(color: Theme.mint.opacity(0.55), radius: 5)

                        VStack(alignment: .leading, spacing: 6) {
                            Text(title)
                                .font(.system(size: 32, weight: .bold, design: .serif))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)

                            if !musclesText.isEmpty {
                                Text(musclesText)
                                    .font(.system(size: 14.5, weight: .regular, design: .serif))
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }

                            HStack(spacing: 10) {
                                HStack(spacing: 5) {
                                    Image(systemName: "clock")
                                        .font(.caption)
                                        .foregroundStyle(Theme.mint)
                                    Text("\(minutes) min")
                                        .font(.system(size: 14, weight: .medium, design: .serif))
                                        .foregroundStyle(Theme.textPrimary)
                                }

                                Rectangle()
                                    .fill(Theme.border)
                                    .frame(width: 1, height: 14)

                                HStack(spacing: 6) {
                                    IntensityBars(intensity: intensity)
                                    Text(intensity.rawValue)
                                        .font(.system(size: 14, weight: .medium, design: .serif))
                                        .foregroundStyle(Theme.textPrimary)
                                }
                            }
                            .padding(.top, 2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)

                // Large circular copper/terracotta Play CTA
                Button(action: onPlayTap) {
                    ZStack {
                        Circle()
                            .fill(Theme.accentGradient)
                            .frame(width: 60, height: 60)
                            .shadow(color: Theme.mint.opacity(0.40), radius: 14, y: 4)
                        Image(systemName: "play.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Theme.onAccent)
                            .offset(x: 2)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(playLabel)
            }
        }
    }

    // MARK: - Recent Workouts List

    @ViewBuilder
    private func recentOrUpcomingList(
        recent: [TrainingSession],
        upcoming: [TrainingPlanDay],
        dailyDay: TrainingPlanDay?,
        training: TrainingState
    ) -> some View {
        if !recent.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(recent.enumerated()), id: \.element.id) { idx, session in
                    recentSessionRow(session, training: training)
                    if idx < recent.count - 1 {
                        Rectangle()
                            .fill(Theme.borderSubtle)
                            .frame(height: 0.7)
                            .padding(.leading, 48)
                    }
                }
            }
        } else {
            let nextDays = upcoming.filter { $0.id != dailyDay?.id }.prefix(3)
            if !nextDays.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(nextDays.enumerated()), id: \.element.id) { idx, day in
                        upcomingDayRow(day, training: training)
                        if idx < nextDays.count - 1 {
                            Rectangle()
                                .fill(Theme.borderSubtle)
                                .frame(height: 0.7)
                                .padding(.leading, 48)
                        }
                    }
                }
            }
        }
    }

    private func recentSessionRow(_ session: TrainingSession, training: TrainingState) -> some View {
        let mins = max(1, Int(round(session.durationSeconds / 60)))
        let symbol = symbolForSession(session, training: training)
        let dateStr = session.startedAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())

        return HStack(spacing: 14) {
            Button {
                selectedSession = session
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: symbol)
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 34)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(session.title)
                            .font(.system(size: 20, weight: .semibold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        Text("\(dateStr)  •  \(mins) min")
                            .font(.system(size: 13.5, weight: .regular, design: .serif))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)

            Button {
                let ids = session.sets.reduce(into: [String]()) { if !$0.contains($1.exerciseID) { $0.append($1.exerciseID) } }
                guard !ids.isEmpty else { return }
                var ok = false
                store.update { ok = $0.training.startManual(ids: ids, title: session.title) }
                if ok { onOpenLiveWorkout() }
            } label: {
                ZStack {
                    Circle()
                        .fill(Theme.mintTint)
                        .frame(width: 36, height: 36)
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .offset(x: 1)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Repeat \(session.title)")
        }
        .padding(.vertical, 14)
    }

    private func upcomingDayRow(_ day: TrainingPlanDay, training: TrainingState) -> some View {
        let symbol = WorkoutVisuals.icon(for: day, in: training)
        let dateStr = day.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())

        return HStack(spacing: 14) {
            Button {
                selectedPlanDay = day
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: symbol)
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 34)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(day.title)
                            .font(.system(size: 20, weight: .semibold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        Text("\(dateStr)  •  \(day.minutes) min")
                            .font(.system(size: 13.5, weight: .regular, design: .serif))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)

            Button {
                var started = false
                store.update { started = $0.training.startDay(day, forceReplaceActive: $0.training.isStaleActive()) }
                if started { onOpenLiveWorkout() } else { selectedPlanDay = day }
            } label: {
                ZStack {
                    Circle()
                        .fill(Theme.mintTint)
                        .frame(width: 36, height: 36)
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.mint)
                        .offset(x: 1)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Start \(day.title)")
        }
        .padding(.vertical, 14)
    }

    // MARK: - Live Inline Search Results

    private func liveSearchResults(query: String) -> some View {
        let matches = Array(WorkoutCatalog.filter(query: query).prefix(8))
        return VStack(alignment: .leading, spacing: 10) {
            Text("\(matches.count) MATCHING WORKOUTS")
                .font(.caption2.weight(.bold))
                .tracking(1.0)
                .foregroundStyle(Theme.mint)

            if matches.isEmpty {
                Text("No workouts match \"\(query)\". Try Push, Pull, Legs, Fat Loss, Core, or Cardio.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 14)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(matches.enumerated()), id: \.element.id) { idx, template in
                        HStack(spacing: 14) {
                            Image(systemName: template.symbol)
                                .font(.system(size: 18))
                                .foregroundStyle(Theme.mint)
                                .frame(width: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(template.title)
                                    .font(.system(size: 17, weight: .semibold, design: .serif))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)
                                Text("\(template.minutes) min  •  \(template.exerciseIDs.count) exercises  •  \(template.difficulty.rawValue)")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            Button {
                                var ok = false
                                store.update { ok = $0.training.startTemplate(template) }
                                if ok {
                                    onOpenLiveWorkout()
                                } else if store.data.training.active != nil {
                                    pendingTemplate = template
                                    confirmReplace = true
                                }
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(Theme.mintTint)
                                        .frame(width: 34, height: 34)
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Theme.mint)
                                        .offset(x: 1)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 12)

                        if idx < matches.count - 1 {
                            Rectangle().fill(Theme.borderSubtle).frame(height: 0.7)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func topMusclesSubtitle(for day: TrainingPlanDay, in training: TrainingState) -> String {
        var seen: [String] = []
        for item in day.items {
            guard let ex = training.exercise(id: item.exerciseID) else { continue }
            for m in ex.primaryMuscles.sorted() {
                let name = ActivityAnatomy.names[m] ?? TrainingFormat.muscle(m)
                if !seen.contains(name) { seen.append(name) }
            }
        }
        return seen.prefix(3).joined(separator: "  •  ")
    }

    private func symbolForSession(_ session: TrainingSession, training: TrainingState) -> String {
        let lower = session.title.lowercased()
        if lower.contains("cardio") || lower.contains("run") || lower.contains("hiit") || lower.contains("fat") {
            return "figure.run"
        }
        if lower.contains("mobility") || lower.contains("stretch") || lower.contains("recovery") {
            return "figure.cooldown"
        }
        return "dumbbell"
    }
}

// MARK: - Quick Adaptive Check-In Sheet (Preserved for Health Check-In)

struct QuickAdaptiveCheckInSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var onOpenFullHealth: () -> Void

    @State private var energy: Int = 3
    @State private var sleepHours: Double = 7.5
    @State private var includeSleep = true
    @State private var stepsText = ""
    @State private var loaded = false

    private let energyLabels = ["Drained", "Low", "Usual", "Good", "Peak"]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ADAPTIVE CHECK-IN")
                        .font(.caption2.weight(.bold))
                        .tracking(1.0)
                        .foregroundStyle(Theme.mint)
                    Text("How does your body feel today?")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Updates readiness and dynamically adapts today's workout load.")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }

                HStack(spacing: 8) {
                    ForEach(1...5, id: \.self) { level in
                        let selected = energy == level
                        Button {
                            energy = level
                        } label: {
                            VStack(spacing: 3) {
                                Text("\(level)")
                                    .font(.headline.monospacedDigit())
                                Text(energyLabels[level - 1])
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(selected ? Theme.mint : Theme.subtleFill))
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Last night's sleep")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(includeSleep ? "\(sleepHours.formatted(.number.precision(.fractionLength(1)))) hours" : "Not logged")
                            .font(.caption)
                            .foregroundStyle(Theme.mint)
                    }
                    Spacer()
                    Stepper("", value: $sleepHours, in: 3.0...12.0, step: 0.5)
                        .labelsHidden()
                        .onChange(of: sleepHours) { _, _ in includeSleep = true }
                }
                .padding(14)
                .glassCard(cornerRadius: 16)

                HStack {
                    Text("Steps (optional)")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    TextField("e.g. 6500", text: $stepsText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 110)
                }
                .padding(14)
                .glassCard(cornerRadius: 16)

                Button {
                    let now = Date()
                    var day = HealthDay(now, source: .manual)
                    day.energy = energy
                    if includeSleep { day.sleepHours = sleepHours }
                    if let steps = Int(stepsText.trimmingCharacters(in: .whitespacesAndNewlines)), (0...500_000).contains(steps) {
                        day.steps = steps
                    }
                    if store.update({ data in
                        data.activity.saveHealth(day)
                        data.refreshPlan(now: now)
                    }) {
                        AppSoundEngine.shared.play(.confirm, prefs: store.data.preferences.audioCoach)
                        dismiss()
                    }
                } label: {
                    Text("Save & Adapt Today")
                        .font(.headline)
                        .foregroundStyle(Theme.onAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)

                Button {
                    onOpenFullHealth()
                } label: {
                    HStack {
                        Image(systemName: "heart.text.square")
                        Text("Open Apple Health Sync & XML Import")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(Theme.mint)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
            .padding(20)
        }
        .darkScreenBackground()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let existing = store.data.activity.health(on: Date())
            if let e = existing.energy { energy = e }
            if let s = existing.sleepHours { sleepHours = s; includeSleep = true }
            if let st = existing.steps { stepsText = "\(st)" }
        }
    }
}
