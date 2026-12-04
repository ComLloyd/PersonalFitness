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
    @State private var pendingStartDay: TrainingPlanDay? = nil
    @State private var pendingAdaptiveFocus: AdaptiveFocus? = nil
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
                                            .foregroundStyle(focus == .recommended ? Color.black : Theme.mint)
                                        Text(focus.rawValue)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(focus == .recommended ? Color.black : Theme.textPrimary)
                                    }
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 9)
                                    .background(
                                        Capsule()
                                            .fill(focus == .recommended ? Theme.mint : Color.white.opacity(0.06))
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

                // Tools
                VStack(spacing: 10) {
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
            .preferredColorScheme(.dark)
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
                }
            }
            Button("Resume current workout") {
                pendingStartDay = nil
                pendingAdaptiveFocus = nil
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
                        .background(Circle().fill(Color.white.opacity(0.08)))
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
            Button(action: onAskCoach) {
                Label("Adjust", systemImage: "sparkles")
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
                    .background(Circle().fill(Color.white.opacity(0.06)))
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
                            .foregroundStyle(Color.black)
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
                    .background(Circle().fill(Color.white.opacity(0.06)))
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
                    .foregroundStyle(isSelected ? Color.black : (isToday ? Theme.mint : Theme.textTertiary))

                Text(day.formatted(.dateTime.day()))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(isSelected ? Color.black : Theme.textPrimary)

                if hasCompleted {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .black))
                        .foregroundStyle(isSelected ? Color.black : Theme.mint)
                        .frame(height: 6)
                } else if hasWorkout {
                    Circle()
                        .fill(isSelected ? Color.black : Theme.mint)
                        .frame(width: 5, height: 5)
                        .frame(height: 6)
                } else {
                    Capsule()
                        .fill(isSelected ? Color.black.opacity(0.35) : Color.white.opacity(0.18))
                        .frame(width: 8, height: 2)
                        .frame(height: 6)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? Theme.mint : (isToday ? Theme.mintTint : Color.white.opacity(0.04)))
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
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)

                    Button {
                        launchAdaptive(focus: .recommended)
                    } label: {
                        Text("Train Again")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.black)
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
                                .background(Capsule().fill(Color.white.opacity(0.06)))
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
                                .foregroundStyle(active ? Color.black : Theme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(active ? Theme.mint.opacity(0.88) : Color.white.opacity(0.06)))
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
                            .foregroundStyle(Color.black)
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
                            .background(Circle().fill(Color.white.opacity(0.08)))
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
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)

                    Button {
                        launchAdaptive(focus: .recommended)
                    } label: {
                        Label("Train Anyway", systemImage: "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.black)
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
                        .foregroundStyle(isToday ? Color.black : Theme.textSecondary)
                    Text(day.formatted(.dateTime.day()))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(isToday ? Color.black : Theme.textPrimary)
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
                            .foregroundStyle(Color.black)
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
    let day: TrainingPlanDay
    var onStartLive: () -> Void = {}

    @State private var preset: LiveIntensityPreset = .normal
    @State private var confirmReplace = false

    var body: some View {
        let state = store.data.training
        let current = state.plan.first(where: { $0.date == day.date }) ?? day
        let isEditablePlanDay = state.plan.contains(where: { $0.date == day.date })
        let intensity = state.estimatedIntensity(for: current)
        let equipment = Set(current.items.compactMap { state.exercise(id: $0.exerciseID) }.flatMap(\.equipment))

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(current.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.mint)
                        Spacer()
                        HStack(spacing: 6) {
                            Text(intensity.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                            IntensityBars(intensity: intensity)
                        }
                    }

                    Text(current.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)

                    HStack(spacing: 14) {
                        Label("\(current.minutes) min", systemImage: "clock")
                        Label("\(current.items.count) exercises", systemImage: "list.bullet")
                        Label(equipment.isEmpty ? "Bodyweight" : "\(equipment.count) gear", systemImage: "dumbbell")
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)

                    let targetedMuscles = Array(Set(current.items.compactMap { state.exercise(id: $0.exerciseID) }.flatMap(\.primaryMuscles))).sorted()
                    if !targetedMuscles.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(targetedMuscles.prefix(6), id: \.self) { m in
                                    Text(ActivityAnatomy.names[m] ?? TrainingFormat.muscle(m))
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(Theme.mint)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(Theme.mintTint))
                                }
                            }
                        }
                    }

                    // Live intensity adaptation selector before starting ANY workout
                    HStack(spacing: 6) {
                        ForEach(LiveIntensityPreset.allCases) { p in
                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) { preset = p }
                            } label: {
                                Text(p.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(preset == p ? Color.black : Theme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(Capsule().fill(preset == p ? Theme.mint.opacity(0.88) : Color.white.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Always allow starting ANY workout day easily!
                    Button {
                        var started = false
                        store.update { started = $0.training.startDay(current, preset: preset) }
                        if started {
                            onStartLive()
                        } else if store.data.training.active != nil {
                            confirmReplace = true
                        }
                    } label: {
                        Label("Start Guided Workout", systemImage: "play.fill")
                            .font(.headline)
                            .foregroundStyle(Color.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
                .padding(18)
                .glassCard(cornerRadius: 22, highlighted: true)

                VStack(alignment: .leading, spacing: 10) {
                    Text("EXERCISES")
                        .font(.caption.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.leading, 4)

                    ForEach(current.items) { item in
                        if let e = state.exercise(id: item.exerciseID) {
                            let scaled = state.scalePrescription(item, preset: preset)
                            VStack(alignment: .leading, spacing: 10) {
                                NavigationLink { TrainingExerciseView(exercise: e) } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(e.name)
                                                .font(.headline)
                                                .foregroundStyle(Theme.textPrimary)
                                            Text(TrainingFormat.target(scaled, metric: store.data.preferences.metric))
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(Theme.mint)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(Theme.textTertiary)
                                    }
                                }
                                .buttonStyle(.plain)

                                HStack {
                                    Text(e.equipment.isEmpty ? "Bodyweight" : e.equipment.map(\.rawValue).sorted().joined(separator: ", "))
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textTertiary)
                                    Spacer()
                                    let alternatives = state.substitutions(for: e.id).filter { next in !current.items.contains { $0.exerciseID == next.id } }
                                    if isEditablePlanDay && !alternatives.isEmpty {
                                        Menu {
                                            ForEach(alternatives) { alt in
                                                Button(alt.name) {
                                                    store.update { _ = $0.training.substitute(planDate: current.date, exerciseID: e.id, with: alt.id) }
                                                }
                                            }
                                        } label: {
                                            Label("Swap", systemImage: "arrow.triangle.2.circlepath")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(Theme.mint)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(Capsule().fill(Theme.mintTint))
                                        }
                                    }
                                }
                            }
                            .padding(15)
                            .glassCard(cornerRadius: 18)
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, Theme.tabBarClearance)
        }
        .darkScreenBackground()
        .navigationTitle(current.title)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Replace your current active workout?", isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("Discard previous & start this", role: .destructive) {
                var started = false
                store.update { started = $0.training.startDay(current, preset: preset, forceReplaceActive: true) }
                if started { onStartLive() }
            }
            Button("Resume current workout") { onStartLive() }
        }
    }
}

struct TrainingRecap: View {
    @EnvironmentObject var store: AppStore
    let session: TrainingSession

    var body: some View {
        let ids = session.sets.reduce(into: [String]()) { if !$0.contains($1.exerciseID) { $0.append($1.exerciseID) } }
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    recapStat("Duration", TrainingFormat.duration(Int(session.durationSeconds)))
                    recapStat("Confirmed Sets", "\(session.sets.count)")
                }

                Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.leading, 4)

                ForEach(ids, id: \.self) { id in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.data.training.exercise(id: id)?.name ?? id)
                            .font(.headline)
                            .foregroundStyle(Theme.textPrimary)
                        ForEach(session.sets.filter { $0.exerciseID == id }) { set in
                            HStack {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(Theme.mint)
                                Text(TrainingFormat.result(set, metric: store.data.preferences.metric))
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.textPrimary.opacity(0.9))
                                Spacer()
                                if store.data.training.isRecord(set) {
                                    Label("PR", systemImage: "medal.fill")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(Color.black)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(Theme.mint))
                                }
                            }
                        }
                    }
                    .padding(15)
                    .glassCard(cornerRadius: 18)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, Theme.tabBarClearance)
        }
        .darkScreenBackground()
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func recapStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .glassCard(cornerRadius: 18)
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
