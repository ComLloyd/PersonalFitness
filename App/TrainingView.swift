import SwiftUI
import FitnessCore

struct TrainingView: View {
    @EnvironmentObject var store: AppStore
    var onStartLive: () -> Void = {}
    var onAskCoach: () -> Void = {}

    @State private var weekOffset = 0
    @State private var manual = false

    private let calendar = Calendar.current

    var body: some View {
        let now = Date()
        let training = store.data.training
        let program = training.programSummary(now: now, calendar: calendar)
        let currentWeekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? calendar.startOfDay(for: now)
        let shownWeekStart = calendar.date(byAdding: .day, value: weekOffset * 7, to: currentWeekStart) ?? currentWeekStart
        let shownDays = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: shownWeekStart) }
        let projectedDays = weekOffset > 0 ? training.projectedPlan(forWeekStarting: shownWeekStart, calendar: calendar) : []

        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    if let active = training.active {
                        Button(action: onStartLive) {
                            HStack(spacing: 14) {
                                WorkoutIconTile(symbol: "play.fill", size: 42)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Workout in progress")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Theme.mint)
                                    Text("\(active.title) · \(active.completedCount)/\(active.targetCount) sets")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.mint)
                            }
                            .padding(15)
                            .glassCard(cornerRadius: 20, highlighted: true)
                        }
                        .buttonStyle(.plain)
                    }

                    programOverviewCard(program: program)

                    weekNavigator(shownWeekStart: shownWeekStart) {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            weekOffset = 0
                            proxy.scrollTo(calendar.startOfDay(for: Date()), anchor: .center)
                        }
                    }

                    VStack(spacing: 10) {
                        ForEach(shownDays, id: \.self) { day in
                            weekDayRow(day: day, training: training, projected: projectedDays, now: now)
                                .id(calendar.startOfDay(for: day))
                        }
                    }

                VStack(spacing: 10) {
                    Button { manual = true } label: {
                        toolRow(icon: "plus.circle.fill", title: "Build a custom workout", subtitle: "Select exercises and order manually")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { TrainingLibraryView() } label: {
                        toolRow(icon: "books.vertical.fill", title: "Exercise library", subtitle: "\(training.exercises.count) exercises · cues, muscles & custom entries")
                    }
                    .buttonStyle(.plain)

                    NavigationLink { TrainingSettingsView() } label: {
                        toolRow(icon: "slider.horizontal.3", title: "Training preferences", subtitle: "Goals, schedule, equipment & restrictions")
                    }
                    .buttonStyle(.plain)
                }

                if !training.history.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Recent Completed")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.leading, 4)

                        ForEach(training.history.sorted { $0.startedAt > $1.startedAt }.prefix(5)) { session in
                            NavigationLink { TrainingRecap(session: session) } label: {
                                HStack(spacing: 12) {
                                    WorkoutIconTile(symbol: "checkmark.circle.fill", size: 38)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(session.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Theme.textPrimary)
                                        Text("\(session.startedAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(session.sets.count) sets · \(TrainingFormat.duration(Int(session.durationSeconds)))")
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
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, Theme.tabBarClearance)
        }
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
    }

    private func programOverviewCard(program: TrainingProgramSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(program.phase.rawValue.uppercased()) PHASE")
                        .font(.caption2.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.mint)
                    Text(program.name)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                }
                Spacer()
                Text("Week \(program.currentWeek)/\(program.totalWeeks)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.mintTint))
            }

            Text(program.phaseDescription)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)

            HStack(spacing: 8) {
                ForEach(program.objectives.prefix(3), id: \.self) { goal in
                    Text(goal.rawValue)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textPrimary.opacity(0.85))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.07)))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(program.daysPerWeek) training days / week")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text("\(program.completedThisWeek) of \(program.targetThisWeek) this week")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.09))
                        Capsule()
                            .fill(Theme.mint)
                            .frame(width: max(6, geo.size.width * program.progressFraction))
                    }
                }
                .frame(height: 5)
            }

            Button(action: onAskCoach) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.caption.weight(.semibold))
                    Text("Ask Coach to adjust this plan")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Theme.mint)
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .glassCard(cornerRadius: 22, highlighted: true)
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
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(weekOffset <= -4 ? Theme.textTertiary : Theme.mint)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .disabled(weekOffset <= -4)
            .accessibilityLabel("Previous week")

            Spacer()
            Button(action: onJumpToday) {
                VStack(spacing: 2) {
                    HStack(spacing: 6) {
                        Text(label)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        if weekOffset != 0 {
                            Text("Today")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.mint))
                        }
                    }
                    Text(range)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .buttonStyle(.plain)
            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { weekOffset = min(3, weekOffset + 1) }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(weekOffset >= 3 ? Theme.textTertiary : Theme.mint)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .disabled(weekOffset >= 3)
            .accessibilityLabel("Next week")
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private func weekDayRow(day: Date, training: TrainingState, projected: [TrainingPlanDay], now: Date) -> some View {
        let isToday = calendar.isDateInToday(day)
        let completed = training.history.first { calendar.isDate($0.planDate ?? $0.startedAt, inSameDayAs: day) }
        let planned = training.plan.first { calendar.isDate($0.date, inSameDayAs: day) && !$0.items.isEmpty }
            ?? projected.first { calendar.isDate($0.date, inSameDayAs: day) && !$0.items.isEmpty }
        let isScheduledWeekday = training.profile.weekdays.contains(calendar.component(.weekday, from: day))

        if let session = completed {
            NavigationLink { TrainingRecap(session: session) } label: {
                HStack(spacing: 12) {
                    dayBadge(day: day, isToday: isToday, active: true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(session.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("Completed · \(session.sets.count) sets · \(TrainingFormat.duration(Int(session.durationSeconds)))")
                            .font(.caption)
                            .foregroundStyle(Theme.mint)
                    }
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.mint)
                }
                .padding(14)
                .glassCard(cornerRadius: 18, highlighted: isToday)
            }
            .buttonStyle(.plain)
        } else if let planDay = planned {
            let intensity = training.estimatedIntensity(for: planDay)
            NavigationLink { TrainingPlanView(day: planDay, onStartLive: onStartLive) } label: {
                HStack(spacing: 12) {
                    dayBadge(day: day, isToday: isToday, active: true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(planDay.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        HStack(spacing: 6) {
                            Text("\(planDay.minutes) min · \(planDay.items.count) exercises · \(intensity.rawValue)")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                            IntensityBars(intensity: intensity)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(14)
                .glassCard(cornerRadius: 18, highlighted: isToday)
            }
            .buttonStyle(.plain)
        } else {
            let isFutureScheduled = day > now && isScheduledWeekday
            HStack(spacing: 10) {
                Text(day.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(isToday ? Theme.mint : Theme.textTertiary)
                    .frame(width: 34, alignment: .leading)
                Text(day.formatted(.dateTime.day()))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(isToday ? Theme.textPrimary : Theme.textTertiary)
                    .frame(width: 22, alignment: .leading)
                Text(isFutureScheduled ? "Adaptive session" : "Recovery")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Image(systemName: isFutureScheduled ? "sparkles" : "leaf")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(isToday ? 0.05 : 0.025))
            )
        }
    }

    private func dayBadge(day: Date, isToday: Bool, active: Bool) -> some View {
        VStack(spacing: 1) {
            Text(day.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(isToday ? Color.black : Theme.textSecondary)
            Text(day.formatted(.dateTime.day()))
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(isToday ? Color.black : (active ? Theme.textPrimary : Theme.textSecondary))
        }
        .frame(width: 42, height: 42)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isToday ? Theme.mint : Color.white.opacity(active ? 0.08 : 0.04))
        )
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

    var body: some View {
        let state = store.data.training
        if let active = state.active, active.planDate == day.date {
            TrainingLiveView(workout: active)
        } else if let session = state.history.last(where: { $0.planDate == day.date }) {
            TrainingRecap(session: session)
        } else {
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

                        if !current.reason.isEmpty {
                            Text(current.reason)
                                .font(.footnote)
                                .foregroundStyle(Theme.textSecondary)
                                .padding(.top, 2)
                        }

                        HStack(spacing: 8) {
                            Image(systemName: "flame")
                                .font(.caption)
                                .foregroundStyle(Theme.emberMid)
                            Text("Warm-up: 2–3 min easy joint circles & light range-of-motion reps before your first set.")
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .padding(.top, 2)

                        if isEditablePlanDay, Calendar.current.isDateInToday(current.date), state.active == nil {
                            Button {
                                var started = false
                                store.update { started = $0.training.startPlanned(on: current.date) }
                                if started { onStartLive() }
                            } label: {
                                Label("Start Guided Workout", systemImage: "play.fill")
                                    .font(.headline)
                                    .foregroundStyle(Color.black)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Capsule().fill(Theme.mint))
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 4)
                        }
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
                                VStack(alignment: .leading, spacing: 10) {
                                    NavigationLink { TrainingExerciseView(exercise: e) } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(e.name)
                                                    .font(.headline)
                                                    .foregroundStyle(Theme.textPrimary)
                                                Text(TrainingFormat.target(item, metric: store.data.preferences.metric))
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

                                    Text(item.note)
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)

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
                    if store.update({ accepted = $0.training.startManual(ids: selected, title: title) }), accepted {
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
