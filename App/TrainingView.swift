import SwiftUI
import FitnessCore

struct TrainingView: View {
    @EnvironmentObject var store: AppStore
    var onStartLive: () -> Void = {}
    var onAskCoach: () -> Void = {}

    @State private var weekOffset = 0
    @State private var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    @State private var selectedPreset: LiveIntensityPreset = .normal
    @State private var manual = false
    @State private var showEquipmentPicker = false
    @State private var pendingStartDay: TrainingPlanDay? = nil
    @State private var pendingAdaptiveFocus: AdaptiveFocus? = nil
    @State private var pendingRoutine: SavedRoutine? = nil
    @State private var pendingEmptyWorkout = false
    @State private var confirmReplaceActive = false

    private let calendar = Calendar.current

    var body: some View {
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let training = store.data.training
        let program = training.programSummary(now: now, calendar: calendar)
        let currentWeekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? today
        let shownWeekStart = calendar.date(byAdding: .day, value: weekOffset * 7, to: currentWeekStart) ?? currentWeekStart
        let shownDays = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: shownWeekStart) }.map { calendar.startOfDay(for: $0) }
        let weekMap = training.weekCalendarPlan(forWeekStarting: shownWeekStart, now: now, calendar: calendar)
        let activeDay = shownDays.contains(selectedDate) ? selectedDate : (shownDays.contains(today) ? today : (shownDays.first ?? today))

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                if let active = training.active {
                    activeBanner(active: active, isStale: training.isStaleActive(asOf: now, calendar: calendar))
                }

                // Compact Program + Phase Header
                programCompactHeader(program: program)

                // Interactive 7-Day Week Calendar
                VStack(spacing: 14) {
                    weekNavigator(shownWeekStart: shownWeekStart) {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            weekOffset = 0
                            selectedDate = today
                        }
                    }

                    HStack(spacing: 6) {
                        ForEach(shownDays, id: \.self) { day in
                            calendarDayPill(
                                day: day,
                                isToday: calendar.isDate(day, inSameDayAs: today),
                                isSelected: calendar.isDate(day, inSameDayAs: activeDay),
                                hasCompleted: training.history.contains { calendar.isDate($0.planDate ?? $0.startedAt, inSameDayAs: day) },
                                hasWorkout: weekMap[day] != nil
                            )
                        }
                    }
                }
                .padding(14)
                .glassCard(cornerRadius: 22, highlighted: true)
                .sensoryFeedback(.selection, trigger: activeDay)

                // Selected Day Spotlight — shows whatever is on that exact day with instant 1-tap Start!
                selectedDayCard(
                    day: activeDay,
                    planned: weekMap[activeDay],
                    completed: training.history.last { calendar.isDate($0.planDate ?? $0.startedAt, inSameDayAs: activeDay) },
                    training: training,
                    isToday: calendar.isDate(activeDay, inSameDayAs: today)
                )

                // 1-Tap Adaptive Quick Start Bar
                VStack(alignment: .leading, spacing: 8) {
                    Text("START ADAPTIVE WORKOUT NOW")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.leading, 4)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(AdaptiveFocus.allCases) { focus in
                                Button {
                                    launchAdaptive(focus: focus)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: iconForFocus(focus))
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(focus == .recommended ? Theme.onAccent : Theme.mint)
                                        Text(focus.rawValue)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(focus == .recommended ? Theme.onAccent : Theme.textPrimary)
                                    }
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 9)
                                    .background(
                                        Capsule()
                                            .fill(focus == .recommended ? Theme.mint : Theme.subtleFill)
                                            .overlay(Capsule().strokeBorder(focus == .recommended ? Color.clear : Theme.borderSubtle, lineWidth: 1))
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                // Week at a Glance — every day in this week clearly listed
                VStack(alignment: .leading, spacing: 8) {
                    Text("WEEK SCHEDULE")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.leading, 4)

                    VStack(spacing: 8) {
                        ForEach(shownDays, id: \.self) { day in
                            weekListRow(
                                day: day,
                                planned: weekMap[day],
                                completed: training.history.last { calendar.isDate($0.planDate ?? $0.startedAt, inSameDayAs: day) },
                                training: training,
                                isToday: calendar.isDate(day, inSameDayAs: today),
                                isSelected: calendar.isDate(day, inSameDayAs: activeDay)
                            )
                        }
                    }
                }

                // My Saved Routines (Hevy / Strong style 1-tap launch)
                if !training.savedRoutines.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("MY ROUTINES")
                            .font(.caption2.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.mint)
                            .padding(.leading, 4)

                        VStack(spacing: 8) {
                            ForEach(training.savedRoutines) { routine in
                                HStack(spacing: 12) {
                                    WorkoutIconTile(symbol: "bookmark.fill", size: 38)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(routine.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Theme.textPrimary)
                                            .lineLimit(1)
                                        Text("\(routine.exerciseIDs.count) exercises")
                                            .font(.caption)
                                            .foregroundStyle(Theme.textSecondary)
                                    }
                                    Spacer()
                                    Button {
                                        var started = false
                                        store.update { started = $0.training.startRoutine(routine, preset: selectedPreset) }
                                        if started {
                                            onStartLive()
                                        } else if store.data.training.active != nil {
                                            pendingRoutine = routine
                                            pendingStartDay = nil
                                            pendingAdaptiveFocus = nil
                                            confirmReplaceActive = true
                                        }
                                    } label: {
                                        Image(systemName: "play.fill")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(Theme.onAccent)
                                            .frame(width: 32, height: 32)
                                            .background(Circle().fill(Theme.mint))
                                    }
                                    .buttonStyle(.plain)

                                    Menu {
                                        Button("Delete Routine", systemImage: "trash", role: .destructive) {
                                            store.update { $0.training.deleteRoutine(id: routine.id) }
                                        }
                                    } label: {
                                        Image(systemName: "ellipsis")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(Theme.textTertiary)
                                            .frame(width: 28, height: 28)
                                    }
                                }
                                .padding(12)
                                .glassCard(cornerRadius: 16)
                            }
                        }
                    }
                }

                // Tools
                VStack(spacing: 10) {
                    Button {
                        var started = false
                        store.update { started = $0.training.startEmptyWorkout() }
                        if started {
                            onStartLive()
                        } else if store.data.training.active != nil {
                            pendingEmptyWorkout = true
                            pendingStartDay = nil
                            pendingAdaptiveFocus = nil
                            pendingRoutine = nil
                            confirmReplaceActive = true
                        }
                    } label: {
                        toolRow(icon: "bolt.circle.fill", title: "Start empty workout", subtitle: "Freestyle gym session · add exercises & log sets as you go")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { ProgramsHubView() } label: {
                        toolRow(icon: "calendar.badge.clock", title: "Structured training programs", subtitle: "\(ProgramsCatalog.programs.count) multi-week programs · Fat Loss, PPL, Upper/Lower & Home")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { WorkoutLibraryView(onStartLive: onStartLive) } label: {
                        toolRow(icon: "square.grid.2x2.fill", title: "Explore workout library", subtitle: "\(WorkoutCatalog.templates.count) curated workouts · strength, cardio, mobility & quick sessions")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { WeeklyReportView() } label: {
                        toolRow(icon: "chart.line.uptrend.xyaxis", title: "Weekly report & challenges", subtitle: "This week vs. last week, tonnage delta & monthly challenges")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { WorkoutHistoryView() } label: {
                        toolRow(icon: "clock.arrow.circlepath", title: "Workout history", subtitle: "\(training.history.count) completed \(training.history.count == 1 ? "session" : "sessions") · search logs, volume & repeat")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { IntervalTimerView() } label: {
                        toolRow(icon: "timer", title: "Interval & HIIT timer", subtitle: "Tabata, EMOM & custom work/rest rounds with streak logging")
                    }
                    .buttonStyle(.plain)

                    Button { manual = true } label: {
                        toolRow(icon: "plus.circle.fill", title: "Build a custom workout", subtitle: "Pick any exercises and start immediately")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { TrainingLibraryView() } label: {
                        toolRow(icon: "books.vertical.fill", title: "Exercise library", subtitle: "\(training.exercises.count) exercises · demos, muscles & custom entries")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { TrainingSettingsView() } label: {
                        toolRow(icon: "slider.horizontal.3", title: "Training preferences", subtitle: "Goals, schedule, equipment & restrictions")
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, Theme.tabBarClearance)
        }
        .sheet(isPresented: $manual) {
            NavigationStack {
                TrainingManualView(onStarted: {
                    manual = false
                    onStartLive()
                })
            }
            .tint(Theme.mint)
        }
        .sheet(isPresented: $showEquipmentPicker) {
            EquipmentPickerSheet()
                .tint(Theme.mint)
        }
        .confirmationDialog("Replace your current active workout?", isPresented: $confirmReplaceActive, titleVisibility: .visible) {
            Button("Discard previous & start new", role: .destructive) {
                if let day = pendingStartDay {
                    var ok = false
                    store.update { ok = $0.training.startDay(day, preset: selectedPreset, forceReplaceActive: true) }
                    pendingStartDay = nil
                    if ok { onStartLive() }
                } else if let focus = pendingAdaptiveFocus {
                    var ok = false
                    store.update { ok = $0.training.startAdaptiveSession(focus: focus, preset: selectedPreset, forceReplaceActive: true) }
                    pendingAdaptiveFocus = nil
                    if ok { onStartLive() }
                } else if let routine = pendingRoutine {
                    var ok = false
                    store.update { ok = $0.training.startRoutine(routine, preset: selectedPreset, forceReplaceActive: true) }
                    pendingRoutine = nil
                    if ok { onStartLive() }
                } else if pendingEmptyWorkout {
                    var ok = false
                    store.update { ok = $0.training.startEmptyWorkout(forceReplaceActive: true) }
                    pendingEmptyWorkout = false
                    if ok { onStartLive() }
                }
            }
            Button("Resume current workout") {
                pendingStartDay = nil
                pendingAdaptiveFocus = nil
                pendingRoutine = nil
                pendingEmptyWorkout = false
                onStartLive()
            }
        } message: {
            Text("You have an unfinished workout in progress. You can resume it or replace it with this new session.")
        }
    }

    // MARK: - Subviews

    private func activeBanner(active: TrainingWorkout, isStale: Bool) -> some View {
        HStack(spacing: 12) {
            Button(action: onStartLive) {
                HStack(spacing: 12) {
                    WorkoutIconTile(symbol: "play.fill", size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isStale ? "Unfinished from \(active.startedAt.formatted(.dateTime.weekday(.abbreviated)))" : "Workout in progress")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isStale ? Color.orange : Theme.mint)
                        Text("\(active.title) · \(active.completedCount)/\(active.targetCount) sets")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)

            if isStale {
                Button {
                    store.update { $0.training.active = nil }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.subtleFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss old workout")
            }
        }
        .padding(14)
        .glassCard(cornerRadius: 18, highlighted: true)
    }

    private func programCompactHeader(program: TrainingProgramSummary) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(program.phase.rawValue.uppercased()) · WEEK \(program.currentWeek)/\(program.totalWeeks)")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.mint)
                Text(program.name)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
            }
            Spacer()
            Button {
                showEquipmentPicker = true
            } label: {
                let count = store.data.training.profile.equipment.count
                Label(count == 0 ? "Equipment" : "Equipment (\(count))", systemImage: "dumbbell.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Theme.mintTint))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
    }

    private func weekNavigator(shownWeekStart: Date, onJumpToday: @escaping () -> Void) -> some View {
        let weekEnd = calendar.date(byAdding: .day, value: 6, to: shownWeekStart) ?? shownWeekStart
        let label = weekOffset == 0 ? "This Week" : (weekOffset == 1 ? "Next Week" : (weekOffset > 1 ? "Week +\(weekOffset)" : (weekOffset == -1 ? "Last Week" : "Past Week")))
        let range = "\(shownWeekStart.formatted(.dateTime.month(.abbreviated).day())) – \(weekEnd.formatted(.dateTime.month(.abbreviated).day()))"
        return HStack {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { weekOffset = max(-4, weekOffset - 1) }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(weekOffset <= -4 ? Theme.textTertiary : Theme.mint)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.subtleFill))
            }
            .buttonStyle(.plain)
            .disabled(weekOffset <= -4)
            .accessibilityLabel("Previous week")

            Spacer()
            Button(action: onJumpToday) {
                HStack(spacing: 6) {
                    Text(label)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("· \(range)")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    if weekOffset != 0 {
                        Text("Today")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.mint))
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { weekOffset = min(4, weekOffset + 1) }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(weekOffset >= 4 ? Theme.textTertiary : Theme.mint)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.subtleFill))
            }
            .buttonStyle(.plain)
            .disabled(weekOffset >= 4)
            .accessibilityLabel("Next week")
        }
    }

    private func calendarDayPill(day: Date, isToday: Bool, isSelected: Bool, hasCompleted: Bool, hasWorkout: Bool) -> some View {
        Button {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                selectedDate = day
            }
        } label: {
            VStack(spacing: 6) {
                Text(day.formatted(.dateTime.weekday(.narrow)))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(isSelected ? Theme.onAccent : (isToday ? Theme.mint : Theme.textTertiary))

                Text(day.formatted(.dateTime.day()))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(isSelected ? Theme.onAccent : Theme.textPrimary)

                if hasCompleted {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .black))
                        .foregroundStyle(isSelected ? Theme.onAccent : Theme.mint)
                        .frame(height: 6)
                } else if hasWorkout {
                    Circle()
                        .fill(isSelected ? Theme.onAccent : Theme.mint)
                        .frame(width: 5, height: 5)
                        .frame(height: 6)
                } else {
                    Capsule()
                        .fill(isSelected ? Theme.onAccent.opacity(0.35) : Theme.border)
                        .frame(width: 8, height: 2)
                        .frame(height: 6)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? Theme.mint : (isToday ? Theme.mintTint : Theme.subtleFill))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(isToday && !isSelected ? Theme.mint.opacity(0.55) : Color.clear, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
    }

    @ViewBuilder
    private func selectedDayCard(
        day: Date,
        planned: TrainingPlanDay?,
        completed: TrainingSession?,
        training: TrainingState,
        isToday: Bool
    ) -> some View {
        let dayHeader = isToday ? "TODAY · \(day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()).uppercased())" : day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()).uppercased()

        if let session = completed {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(dayHeader)
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.mint)
                    Spacer()
                    Label("Completed", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                }
                Text(session.title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("\(session.sets.count) confirmed sets · \(TrainingFormat.duration(Int(session.durationSeconds)))")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)

                HStack(spacing: 10) {
                    NavigationLink { TrainingRecap(session: session) } label: {
                        Text("View Recap")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(Theme.subtleFill))
                    }
                    .buttonStyle(.plain)

                    Button {
                        launchAdaptive(focus: .recommended)
                    } label: {
                        Text("Train Again")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
            .glassCard(cornerRadius: 22, highlighted: true)
        } else if let planDay = planned {
            let intensity = training.estimatedIntensity(for: planDay)
            let names = planDay.items.compactMap { training.exercise(id: $0.exerciseID)?.name }

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(dayHeader)
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.mint)
                    Spacer()
                    HStack(spacing: 6) {
                        Text(intensity.rawValue)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                        IntensityBars(intensity: intensity)
                    }
                }

                Text(planDay.title)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)

                HStack(spacing: 12) {
                    Label("\(planDay.minutes) min", systemImage: "clock")
                    Label("\(planDay.items.count) exercises", systemImage: "list.bullet")
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.textSecondary)

                // Compact horizontal preview of movements
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(names, id: \.self) { exName in
                            Text(exName)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Theme.textPrimary.opacity(0.85))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Theme.subtleFill))
                        }
                    }
                }

                // Live Adaptive Intensity Dial
                HStack(spacing: 6) {
                    ForEach(LiveIntensityPreset.allCases) { preset in
                        let active = selectedPreset == preset
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) { selectedPreset = preset }
                        } label: {
                            Text(preset.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(active ? Theme.onAccent : Theme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(active ? Theme.mint.opacity(0.88) : Theme.subtleFill))
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        launchDay(planDay)
                    } label: {
                        Label("Start Workout", systemImage: "play.fill")
                            .font(.headline)
                            .foregroundStyle(Theme.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)

                    NavigationLink { TrainingPlanView(day: planDay, onStartLive: onStartLive) } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.mint)
                            .frame(width: 48, height: 48)
                            .background(Circle().fill(Theme.subtleFill))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Customize workout")
                }
            }
            .padding(18)
            .glassCard(cornerRadius: 22, highlighted: true)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(dayHeader)
                        .font(.caption2.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Image(systemName: "leaf.fill")
                        .foregroundStyle(Theme.mint.opacity(0.75))
                }
                Text("Recovery & Rest Day")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("Planned recovery preserves your streak and lets trained muscles rebuild. Want to move anyway?")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)

                HStack(spacing: 10) {
                    Button {
                        launchAdaptive(focus: .mobility, minutes: 15)
                    } label: {
                        Label("15m Mobility", systemImage: "figure.cooldown")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(Theme.subtleFill))
                    }
                    .buttonStyle(.plain)

                    Button {
                        launchAdaptive(focus: .recommended)
                    } label: {
                        Label("Train Anyway", systemImage: "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(18)
            .glassCard(cornerRadius: 22)
        }
    }

    private func weekListRow(
        day: Date,
        planned: TrainingPlanDay?,
        completed: TrainingSession?,
        training: TrainingState,
        isToday: Bool,
        isSelected: Bool
    ) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                selectedDate = day
            }
        } label: {
            HStack(spacing: 12) {
                VStack(spacing: 1) {
                    Text(day.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(isToday ? Theme.onAccent : Theme.textSecondary)
                    Text(day.formatted(.dateTime.day()))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(isToday ? Theme.onAccent : Theme.textPrimary)
                }
                .frame(width: 38, height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(isToday ? Theme.mint : Color.white.opacity(planned != nil || completed != nil ? 0.08 : 0.03))
                )

                if let session = completed {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("Completed · \(session.sets.count) sets")
                            .font(.caption)
                            .foregroundStyle(Theme.mint)
                    }
                    Spacer()
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.mint)
                } else if let planDay = planned {
                    let intensity = training.estimatedIntensity(for: planDay)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(planDay.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        HStack(spacing: 6) {
                            Text("\(planDay.minutes) min · \(planDay.items.count) ex · \(intensity.rawValue)")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                            IntensityBars(intensity: intensity)
                        }
                    }
                    Spacer()
                    Button {
                        launchDay(planDay)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Start \(planDay.title)")
                } else {
                    Text("Recovery")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    Image(systemName: "leaf")
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(isSelected ? 0.07 : 0.03))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(isSelected ? Theme.mint.opacity(0.42) : Theme.borderSubtle, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func launchDay(_ day: TrainingPlanDay) {
        var started = false
        store.update { started = $0.training.startDay(day, preset: selectedPreset) }
        if started {
            onStartLive()
        } else if store.data.training.active != nil {
            pendingStartDay = day
            pendingAdaptiveFocus = nil
            confirmReplaceActive = true
        }
    }

    private func launchAdaptive(focus: AdaptiveFocus, minutes: Int? = nil) {
        var started = false
        store.update { started = $0.training.startAdaptiveSession(focus: focus, minutes: minutes, preset: selectedPreset) }
        if started {
            onStartLive()
        } else if store.data.training.active != nil {
            pendingAdaptiveFocus = focus
            pendingStartDay = nil
            confirmReplaceActive = true
        }
    }

    private func iconForFocus(_ focus: AdaptiveFocus) -> String {
        switch focus {
        case .recommended: return "sparkles"
        case .upper: return "dumbbell.fill"
        case .lower: return "figure.strengthtraining.traditional"
        case .fullBody: return "figure.mixed.cardio"
        case .conditioning: return "flame.fill"
        case .core: return "figure.core.training"
        case .mobility: return "figure.cooldown"
        }
    }

    private func toolRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 13) {
            WorkoutIconTile(symbol: icon, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(subtitle)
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
}

struct TrainingPlanView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let day: TrainingPlanDay
    var onStartLive: () -> Void = {}

    @State private var preset: LiveIntensityPreset = .normal
    @State private var includeWarmup = false
    @State private var confirmReplace = false

    var body: some View {
        let state = store.data.training
        let current = state.plan.first(where: { $0.date == day.date }) ?? day
        let isEditablePlanDay = state.plan.contains(where: { $0.date == day.date })
        let intensity = state.estimatedIntensity(for: current)
        let totalSets = current.items.reduce(0) { $0 + state.scalePrescription($1, preset: preset).sets }

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 195, tintOpacity: 0.25)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Top bar: circular < back + circular ••• menu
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
                        .accessibilityLabel("Back")

                        Spacer()

                        Menu {
                            ForEach(LiveIntensityPreset.allCases) { p in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.16)) { preset = p }
                                } label: {
                                    if preset == p {
                                        Label("Intensity: \(p.rawValue)", systemImage: "checkmark")
                                    } else {
                                        Text("Intensity: \(p.rawValue)")
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Theme.mint)
                                .frame(width: 40, height: 40)
                                .background(
                                    Circle()
                                        .fill(Theme.surface.opacity(0.85))
                                        .overlay(Circle().strokeBorder(Theme.border, lineWidth: 1))
                                )
                        }
                    }
                    .padding(.top, 8)

                    // Kicker, Title, Date
                    VStack(alignment: .leading, spacing: 6) {
                        Text("FROM YOUR PLAN")
                            .font(.caption.weight(.semibold))
                            .tracking(2.2)
                            .foregroundStyle(Theme.mint)

                        Text(current.title)
                            .font(.system(size: 34, weight: .bold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)

                        Text(current.date.formatted(.dateTime.month(.abbreviated).day().year()))
                            .font(.system(size: 15, weight: .regular, design: .serif).italic())
                            .foregroundStyle(Theme.textSecondary)
                    }

                    // 3-stat horizontal strip (matches approved Workout Detail mockup)
                    HStack(spacing: 0) {
                        detailStat(icon: "timer", bold: "\(current.minutes)", unit: "min")
                        verticalStatDivider
                        detailStat(icon: "square.stack.3d.up.fill", bold: "\(totalSets)", unit: "sets")
                        verticalStatDivider
                        detailStat(icon: "chart.bar.fill", bold: intensity.rawValue, unit: "intensity")
                    }
                    .padding(.vertical, 6)

                    // Subtle glowing mint horizon divider
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [Color.clear, Theme.mint.opacity(0.55), Color.clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(height: 1)
                        .shadow(color: Theme.mint.opacity(0.4), radius: 6)

                    // Clean Exercise Timeline (vertical mint line + ExercisePictogram + compact sets pill)
                    HStack(alignment: .top, spacing: 14) {
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [Theme.mint.opacity(0.15), Theme.mint.opacity(0.85), Theme.mint.opacity(0.15)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 2)
                            .padding(.vertical, 10)

                        VStack(spacing: 0) {
                            ForEach(Array(current.items.enumerated()), id: \.element.id) { idx, item in
                                if let e = state.exercise(id: item.exerciseID) {
                                    let scaled = state.scalePrescription(item, preset: preset)
                                    let alternatives = state.substitutions(for: e.id).filter { next in !current.items.contains { $0.exerciseID == next.id } }

                                    HStack(spacing: 14) {
                                        NavigationLink { TrainingExerciseView(exercise: e) } label: {
                                            HStack(spacing: 14) {
                                                ExercisePictogram(exercise: e, size: 36)
                                                VStack(alignment: .leading, spacing: 3) {
                                                    Text(e.name)
                                                        .font(.headline.weight(.semibold))
                                                        .foregroundStyle(Theme.textPrimary)
                                                    Text(compactPrescriptionSubtitle(scaled))
                                                        .font(.subheadline)
                                                        .foregroundStyle(Theme.textSecondary)
                                                }
                                            }
                                        }
                                        .buttonStyle(.plain)

                                        Spacer()

                                        if isEditablePlanDay && !alternatives.isEmpty {
                                            Menu {
                                                ForEach(alternatives) { alt in
                                                    Button("Swap to \(alt.name)") {
                                                        store.updatePlanWithUndo { _ = $0.training.substitute(planDate: current.date, exerciseID: e.id, with: alt.id) }
                                                    }
                                                }
                                            } label: {
                                                setsPill(scaled.sets)
                                            }
                                        } else {
                                            setsPill(scaled.sets)
                                        }
                                    }
                                    .padding(.vertical, 14)

                                    if idx < current.items.count - 1 {
                                        Rectangle()
                                            .fill(Theme.surface.opacity(0.85))
                                            .frame(height: 0.6)
                                    }
                                }
                            }
                        }
                    }

                    // Optional WithU-style 3-minute Dynamic Warm-Up toggle
                    Toggle(isOn: $includeWarmup) {
                        HStack(spacing: 10) {
                            Image(systemName: "flame")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Add 3-min dynamic warm-up")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text("Prepends mobility & activation drills before your first lift")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                    .tint(Theme.mint)
                    .padding(14)
                    .glassCard(cornerRadius: 16, highlighted: includeWarmup)

                    // Obvious 1-tap Start CTA
                    Button {
                        let launchDay = dayWithOptionalWarmup(current, training: state)
                        var started = false
                        store.update { started = $0.training.startDay(launchDay, preset: preset) }
                        if started {
                            onStartLive()
                        } else if store.data.training.active != nil {
                            confirmReplace = true
                        }
                    } label: {
                        Label("Start Guided Workout", systemImage: "play.fill")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Capsule().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, Theme.tabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Replace your current active workout?", isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("Discard previous & start this", role: .destructive) {
                let launchDay = dayWithOptionalWarmup(current, training: state)
                var started = false
                store.update { started = $0.training.startDay(launchDay, preset: preset, forceReplaceActive: true) }
                if started { onStartLive() }
            }
            Button("Resume current workout") { onStartLive() }
        }
    }

    private func dayWithOptionalWarmup(_ day: TrainingPlanDay, training: TrainingState) -> TrainingPlanDay {
        guard includeWarmup else { return day }
        var copy = day
        let warmupIDs = ["shoulder-circles", "hip-flexor"].filter { id in
            training.exercise(id: id) != nil && !copy.items.contains(where: { $0.exerciseID == id })
        }
        let warmups = warmupIDs.map { id in
            TrainingPrescription(exerciseID: id, sets: 1, reps: 0, kg: 0, seconds: 45, rest: 15, note: "Dynamic warm-up")
        }
        copy.items = warmups + copy.items
        return copy
    }

    private var verticalStatDivider: some View {
        Rectangle()
            .fill(Theme.border)
            .frame(width: 1, height: 22)
            .padding(.horizontal, 12)
    }

    private func detailStat(icon: String, bold: String, unit: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.mint)
            Text(bold)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
            Text(unit)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func setsPill(_ count: Int) -> some View {
        Text("\(count) \(count == 1 ? "set" : "sets")")
            .font(.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.mint)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(Theme.mint.opacity(0.08))
                    .overlay(Capsule().strokeBorder(Theme.mint.opacity(0.45), lineWidth: 1))
            )
    }

    private func compactPrescriptionSubtitle(_ item: TrainingPrescription) -> String {
        if item.seconds > 0 { return "\(item.seconds) sec" }
        if item.reps > 0 { return "\(item.reps) reps" }
        return TrainingFormat.target(item, metric: store.data.preferences.metric)
    }
}

struct TrainingRecap: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let session: TrainingSession
    @State private var confirmRepeatReplace = false

    var body: some View {
        let ids = session.sets.reduce(into: [String]()) { if !$0.contains($1.exerciseID) { $0.append($1.exerciseID) } }
        let minutes = max(1, Int(round(session.durationSeconds / 60)))
        let ratedEfforts = session.sets.map(\.effort).filter { $0 > 0 }
        let avgEffort = ratedEfforts.isEmpty ? nil : Int(round(Double(ratedEfforts.reduce(0, +)) / Double(ratedEfforts.count)))

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 195, tintOpacity: 0.25)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Top bar: circular < back + circular ••• menu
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
                        .accessibilityLabel("Back")

                        Spacer()

                        Menu {
                            Button {
                                repeatThisWorkout(force: false)
                            } label: {
                                Label("Repeat Workout", systemImage: "arrow.clockwise")
                            }
                            Button {
                                store.update { _ = $0.training.saveRoutine(title: session.title, exerciseIDs: ids) }
                            } label: {
                                Label("Save as Reusable Routine", systemImage: "bookmark.fill")
                            }
                            ShareLink(item: store.data.training.shareSummary(for: session, metric: store.data.preferences.metric)) {
                                Label("Share Workout Summary", systemImage: "square.and.arrow.up")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Theme.mint)
                                .frame(width: 40, height: 40)
                                .background(
                                    Circle()
                                        .fill(Theme.surface.opacity(0.85))
                                        .overlay(Circle().strokeBorder(Theme.border, lineWidth: 1))
                                )
                        }
                    }
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("WORKOUT RECAP")
                            .font(.caption.weight(.semibold))
                            .tracking(2.2)
                            .foregroundStyle(Theme.mint)

                        Text(session.title)
                            .font(.system(size: 34, weight: .bold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)

                        Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.system(size: 15, weight: .regular, design: .serif).italic())
                            .foregroundStyle(Theme.textSecondary)
                    }

                    // 3-stat horizontal strip (min | sets | volume or effort)
                    HStack(spacing: 0) {
                        recapInlineStat(icon: "timer", bold: "\(minutes)", unit: "min")
                        Rectangle().fill(Theme.border).frame(width: 1, height: 22).padding(.horizontal, 10)
                        recapInlineStat(icon: "square.stack.3d.up.fill", bold: "\(session.sets.count)", unit: "sets")
                        Rectangle().fill(Theme.border).frame(width: 1, height: 22).padding(.horizontal, 10)
                        if session.totalVolumeKg > 0 {
                            let vol = store.data.preferences.metric ? session.totalVolumeKg : (session.totalVolumeKg / 0.45359237)
                            recapInlineStat(icon: "scalemass.fill", bold: Int(vol.rounded()).formatted(), unit: store.data.preferences.metric ? "kg" : "lb")
                        } else {
                            recapInlineStat(icon: "chart.bar.fill", bold: avgEffort.map { "\($0)/10" } ?? "—", unit: "effort")
                        }
                    }
                    .padding(.vertical, 6)

                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [Color.clear, Theme.mint.opacity(0.55), Color.clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(height: 1)
                        .shadow(color: Theme.mint.opacity(0.4), radius: 6)

                    // Exercise Timeline matching approved Workout Detail mockup
                    HStack(alignment: .top, spacing: 14) {
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [Theme.mint.opacity(0.15), Theme.mint.opacity(0.85), Theme.mint.opacity(0.15)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: 2)
                            .padding(.vertical, 10)

                        VStack(spacing: 0) {
                            ForEach(Array(ids.enumerated()), id: \.element) { idx, id in
                                let ex = store.data.training.exercise(id: id)
                                let exSets = session.sets.filter { $0.exerciseID == id }
                                let hasPR = exSets.contains { store.data.training.isRecord($0) }

                                HStack(spacing: 14) {
                                    ExercisePictogram(exercise: ex, size: 36)

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(ex?.name ?? id)
                                                .font(.headline.weight(.semibold))
                                                .foregroundStyle(Theme.textPrimary)
                                            if hasPR {
                                                Text("PR")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(Theme.onAccent)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Capsule().fill(Theme.mint))
                                            }
                                        }
                                        Text(summaryLine(for: exSets))
                                            .font(.subheadline)
                                            .foregroundStyle(Theme.textSecondary)
                                    }

                                    Spacer()

                                    Text("\(exSets.count) \(exSets.count == 1 ? "set" : "sets")")
                                        .font(.caption.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(Theme.mint)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(
                                            Capsule()
                                                .fill(Theme.mint.opacity(0.08))
                                                .overlay(Capsule().strokeBorder(Theme.mint.opacity(0.45), lineWidth: 1))
                                        )
                                }
                                .padding(.vertical, 14)

                                if idx < ids.count - 1 {
                                    Rectangle()
                                        .fill(Theme.surface.opacity(0.85))
                                        .frame(height: 0.6)
                                }
                            }
                        }
                    }

                    Button {
                        repeatThisWorkout(force: false)
                    } label: {
                        Label("Repeat Workout", systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.mint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .glassCard(cornerRadius: 16, highlighted: true)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, Theme.tabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Replace your active workout?", isPresented: $confirmRepeatReplace, titleVisibility: .visible) {
            Button("Discard active & repeat this", role: .destructive) {
                repeatThisWorkout(force: true)
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func recapInlineStat(icon: String, bold: String, unit: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.mint)
            Text(bold)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
            Text(unit)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func summaryLine(for sets: [TrainingSet]) -> String {
        guard let first = sets.first else { return "" }
        if first.seconds > 0 { return "\(first.seconds) sec" }
        if first.reps > 0 {
            if first.kg > 0 {
                return "\(first.reps) reps · \(TrainingFormat.load(first.kg, metric: store.data.preferences.metric))"
            }
            return "\(first.reps) reps"
        }
        return TrainingFormat.result(first, metric: store.data.preferences.metric)
    }

    private func repeatThisWorkout(force: Bool) {
        let ids = session.sets.reduce(into: [String]()) { if !$0.contains($1.exerciseID) { $0.append($1.exerciseID) } }
        guard !ids.isEmpty else { return }
        var started = false
        store.update { state in
            if force || state.training.isStaleActive() { state.training.active = nil }
            started = state.training.startManual(ids: ids, title: session.title)
        }
        if started {
            NotificationCenter.default.post(name: .openTrainingTab, object: nil)
        } else if store.data.training.active != nil {
            confirmRepeatReplace = true
        }
    }
}

private struct TrainingManualView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    var onStarted: () -> Void = {}
    @State private var selected: [String] = []
    @State private var title = ""
    @State private var search = ""

    var body: some View {
        let state = store.data.training
        let options = state.exercises.filter {
            state.eligible($0) && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search))
        }.sorted { $0.name < $1.name }

        List {
            TextField("Workout name", text: $title)
            if !selected.isEmpty {
                Section("Workout order") {
                    ForEach(selected, id: \.self) { id in Text(state.exercise(id: id)?.name ?? id) }
                        .onMove { selected.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { selected.remove(atOffsets: $0) }
                }
            }
            Section("Available exercises") {
                if options.isEmpty { Text("No matching exercises for this location and experience level.").foregroundStyle(.secondary) }
                ForEach(options) { e in
                    Button {
                        if let index = selected.firstIndex(of: e.id) { selected.remove(at: index) }
                        else { selected.append(e.id) }
                    } label: {
                        HStack {
                            Text(e.name)
                            Spacer()
                            Image(systemName: selected.contains(e.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selected.contains(e.id) ? Theme.mint : Theme.textTertiary)
                        }
                    }
                }
            }
        }
        .darkListStyle()
        .navigationTitle("Build a workout")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Start") {
                    var accepted = false
                    if store.update({
                        if $0.training.isStaleActive() { $0.training.active = nil }
                        accepted = $0.training.startManual(ids: selected, title: title)
                    }), accepted {
                        dismiss()
                        onStarted()
                    }
                }
                .disabled(selected.isEmpty)
            }
            ToolbarItem(placement: .bottomBar) { EditButton() }
        }
    }
}

/// Interactive Equipment Checklist Sheet — lets you select the exact equipment you own
/// (Barbell, Bench, Dumbbells, Treadmill, Rowing Machine, etc.) and immediately rebuilds your weekly plan.
struct EquipmentPickerSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let profile = store.data.training.profile
        let owned = profile.equipment

        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Select everything you have access to. Your weekly plan and workout suggestions will only use exercises matching your gear.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)

                    // Quick Location Presets
                    HStack(spacing: 8) {
                        ForEach(profile.locations) { loc in
                            let selected = profile.locationID == loc.id
                            Button {
                                store.update { data in
                                    data.training.profile.locationID = loc.id
                                    data.training.refreshPlan(now: Date())
                                }
                            } label: {
                                Text(loc.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(selected ? Theme.onAccent : Theme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(
                                        Capsule()
                                            .fill(selected ? Theme.mint : Theme.subtleFill)
                                            .overlay(Capsule().strokeBorder(selected ? Color.clear : Theme.borderSubtle, lineWidth: 1))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    EditorialHairline()

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(TrainingGear.allCases, id: \.self) { gear in
                            let isOwned = owned.contains(gear)
                            Button {
                                store.update { data in
                                    let locID = data.training.profile.locationID
                                    if let idx = data.training.profile.locations.firstIndex(where: { $0.id == locID }) {
                                        if data.training.profile.locations[idx].equipment.contains(gear) {
                                            data.training.profile.locations[idx].equipment.remove(gear)
                                        } else {
                                            data.training.profile.locations[idx].equipment.insert(gear)
                                        }
                                        data.training.refreshPlan(now: Date())
                                    }
                                }
                            } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: isOwned ? "checkmark.circle.fill" : gear.symbol)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(isOwned ? Theme.onAccent : Theme.mint)
                                        .frame(width: 20)
                                    Text(gear.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(isOwned ? Theme.onAccent : Theme.textPrimary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 12)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(isOwned ? Theme.mint : Theme.subtleFill)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .strokeBorder(isOwned ? Color.clear : Theme.borderSubtle, lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button {
                        store.refreshPlan(now: Date())
                        dismiss()
                    } label: {
                        Text("Update My Plan (\(owned.count) selected)")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(Theme.accentGradient))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                }
                .padding(20)
            }
            .darkScreenBackground()
            .navigationTitle("My Equipment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
