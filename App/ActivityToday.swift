import SwiftUI
import FitnessCore

struct TodayView: View {
    @EnvironmentObject var store: AppStore
    var onOpenProfile: () -> Void
    var onOpenCoach: () -> Void
    var onOpenLiveWorkout: () -> Void

    @State private var selectedPlanDay: TrainingPlanDay?
    @State private var selectedSession: TrainingSession?
    @State private var showHealth = false
    @State private var showQuickCheckIn = false
    @State private var deckOffset = 0
    @State private var dragTranslation: CGFloat = 0

    private let calendar = Calendar.current

    var body: some View {
        let now = Date()
        let training = store.data.training
        let activity = store.data.activity
        let index = ActivityIndex(training: training, activity: activity, calendar: calendar)
        let readiness = activity.readiness(on: now, index: index)
        let health = activity.health(on: now, calendar: calendar)
        let consistency = index.rollingConsistency(asOf: now, recoveryDays: activity.recoveryDays)
        let today = calendar.startOfDay(for: now)
        let isStaleActive = training.isStaleActive(asOf: now, calendar: calendar)
        let todayActive = isStaleActive ? nil : training.active
        let todayPlan = training.plan.first { calendar.isDate($0.date, inSameDayAs: now) && !$0.items.isEmpty }
        let finishedToday = training.history.filter { calendar.isDate($0.startedAt, inSameDayAs: now) }
        let thisWeekUpcoming = training.plan
            .filter { !$0.items.isEmpty && $0.date > today && !calendar.isDate($0.date, inSameDayAs: now) }
            .sorted { $0.date < $1.date }
        let nextWeekStart = calendar.date(byAdding: .day, value: 7, to: today) ?? today
        let projectedExtra = training.projectedPlan(forWeekStarting: nextWeekStart, calendar: calendar)
            .filter { p in !p.items.isEmpty && !thisWeekUpcoming.contains(where: { calendar.isDate($0.date, inSameDayAs: p.date) }) }
        let upcoming = (thisWeekUpcoming + projectedExtra).sorted { $0.date < $1.date }
        let heroDay: TrainingPlanDay? = {
            if let todayPlan, !finishedToday.contains(where: { $0.planDate.map { calendar.isDate($0, inSameDayAs: now) } ?? false }) {
                return todayPlan
            }
            return nil
        }()
        let deckItems = Array((heroDay != nil ? upcoming : Array(upcoming.dropFirst())).prefix(6))
        let promotedHero = heroDay ?? (finishedToday.isEmpty ? upcoming.first : nil)

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 195, opacity: 0.62)
                .ignoresSafeArea(edges: .top)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    headerSection(now: now, consistency: consistency)

                    if isStaleActive, let stale = training.active {
                        HStack(spacing: 10) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.orange)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Unfinished from \(stale.startedAt.formatted(.dateTime.weekday(.abbreviated)))")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.orange)
                                Text(stale.title)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button("Resume") { onOpenLiveWorkout() }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                                .buttonStyle(.plain)
                            Button("Discard") {
                                store.update { $0.training.active = nil }
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .glassCard(cornerRadius: 16)
                    }

                    DailyHealthSummaryCard(
                        health: health,
                        readinessScore: readiness.score,
                        onTap: { showQuickCheckIn = true }
                    )

                    VStack(spacing: 0) {
                        heroWorkoutCard(
                            now: now,
                            active: todayActive,
                            todayPlan: promotedHero,
                            isTodayScheduled: heroDay != nil,
                            finishedToday: finishedToday,
                            training: training
                        )
                        .zIndex(20)

                        if !deckItems.isEmpty {
                            UpcomingWorkoutDeck(
                                items: deckItems,
                                training: training,
                                now: now,
                                deckOffset: $deckOffset,
                                dragTranslation: $dragTranslation,
                                onSelect: { selectedPlanDay = $0 }
                            )
                            .padding(.top, -8)
                            .zIndex(10)
                        }
                    }

                    Button(action: onOpenCoach) {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.mint)
                                .padding(.top, 2)

                            Rectangle()
                                .fill(Color.white.opacity(0.16))
                                .frame(width: 1, height: 34)

                            Text(CoachEngine.todayInsight(data: store.data, now: now))
                                .font(.subheadline)
                                .foregroundStyle(Color.white.opacity(0.84))
                                .multilineTextAlignment(.leading)
                                .lineSpacing(3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 4)
                        .padding(.top, 12)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Coach insight")

                    NavigationLink {
                        WorkoutLibraryView(onStartLive: onOpenLiveWorkout)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "square.grid.2x2")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                            Text("Explore all \(WorkoutCatalog.templates.count) workouts")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .glassCard(cornerRadius: 16)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, Theme.tabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $selectedPlanDay) { day in
            TrainingPlanView(day: day, onStartLive: onOpenLiveWorkout)
        }
        .navigationDestination(item: $selectedSession) { session in
            TrainingRecap(session: session)
        }
        .navigationDestination(isPresented: $showHealth) {
            ActivityHealthView()
        }
        .sheet(isPresented: $showQuickCheckIn) {
            NavigationStack {
                QuickAdaptiveCheckInSheet {
                    showQuickCheckIn = false
                    showHealth = true
                }
            }
            .presentationDetents([.medium, .large])
            .preferredColorScheme(.dark)
            .tint(Theme.mint)
        }
        .onChange(of: deckItems.count) { _, count in
            if deckOffset >= max(1, count) { deckOffset = 0 }
        }
        .onAppear {
            if let first = store.data.training.plan.first, first.date < today {
                store.refreshPlan(now: Date())
            }
        }
    }

    @ViewBuilder
    private func headerSection(now: Date, consistency: ConsistencyWindow) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button(action: onOpenProfile) {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 40, height: 40)
                        .background(
                            Circle()
                                .fill(Color(red: 0.07, green: 0.11, blue: 0.10).opacity(0.82))
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Profile and settings")

                Spacer()
            }

            HStack(alignment: .center, spacing: 10) {
                Text("Today")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)

                Image(systemName: consistency.todayConsistent ? "flame.fill" : "flame")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(
                        consistency.todayConsistent
                            ? AnyShapeStyle(LinearGradient(colors: [Theme.emberBright, Theme.emberMid, Theme.emberDeep], startPoint: .top, endPoint: .bottom))
                            : AnyShapeStyle(Color.white.opacity(0.32))
                    )
                    .shadow(color: consistency.todayConsistent ? Theme.emberMid.opacity(0.65) : .clear, radius: 7)
                    .accessibilityLabel(consistency.todayConsistent ? "Daily consistency complete" : "Daily session pending")

                Rectangle()
                    .fill(Color.white.opacity(0.22))
                    .frame(width: 1, height: 18)

                Text(now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)

                Spacer()
            }

            ContinuousFireDivider(progress: consistency.progress, intensity: consistency.intensity)
        }
    }

    @ViewBuilder
    private func heroWorkoutCard(
        now: Date,
        active: TrainingWorkout?,
        todayPlan: TrainingPlanDay?,
        isTodayScheduled: Bool,
        finishedToday: [TrainingSession],
        training: TrainingState
    ) -> some View {
        if let active {
            cinematicCard(
                title: active.title,
                subtitle: "In progress · \(active.completedCount)/\(active.targetCount) sets",
                intensity: .high,
                icon: "dumbbell.fill",
                imageName: "WorkoutStrength",
                playSymbol: "play.fill",
                playLabel: "Resume workout",
                onCardTap: onOpenLiveWorkout,
                onPlayTap: onOpenLiveWorkout
            )
        } else if let day = todayPlan {
            let intensity = training.estimatedIntensity(for: day)
            let dayNote = isTodayScheduled ? "" : " · \(day.date.formatted(.dateTime.weekday(.abbreviated)))"
            cinematicCard(
                title: day.title,
                subtitle: "\(day.minutes) min · \(day.items.count) ex · \(intensity.rawValue)\(dayNote)",
                intensity: intensity,
                icon: WorkoutVisuals.icon(for: day, in: training),
                imageName: WorkoutVisuals.imageName(for: day, in: training),
                playSymbol: "play.fill",
                playLabel: "Start workout",
                onCardTap: { selectedPlanDay = day },
                onPlayTap: {
                    var started = false
                    store.update { started = $0.training.startDay(day, forceReplaceActive: $0.training.isStaleActive()) }
                    if started { onOpenLiveWorkout() } else { selectedPlanDay = day }
                }
            )
        } else if let latest = finishedToday.last {
            cinematicCard(
                title: latest.title,
                subtitle: "Completed · \(latest.sets.count) confirmed sets",
                intensity: .moderate,
                icon: "checkmark.circle.fill",
                imageName: "WorkoutStrength",
                playSymbol: "checkmark",
                playLabel: "View completed workout",
                onCardTap: { selectedSession = latest },
                onPlayTap: { selectedSession = latest }
            )
        } else {
            cinematicCard(
                title: "Active Recovery",
                subtitle: "Planned recovery day · Tap play for 15m mobility",
                intensity: .low,
                icon: "leaf.fill",
                imageName: "WorkoutCardio",
                playSymbol: "play.fill",
                playLabel: "Start mobility flow",
                onCardTap: { NotificationCenter.default.post(name: .openTrainingTab, object: nil) },
                onPlayTap: {
                    var started = false
                    store.update { started = $0.training.startAdaptiveSession(focus: .mobility, minutes: 15, forceReplaceActive: $0.training.isStaleActive()) }
                    if started { onOpenLiveWorkout() }
                }
            )
        }
    }

    private func cinematicCard(
        title: String,
        subtitle: String,
        intensity: TrainingIntensity,
        icon: String,
        imageName: String,
        playSymbol: String,
        playLabel: String,
        onCardTap: @escaping () -> Void,
        onPlayTap: @escaping () -> Void
    ) -> some View {
        ZStack(alignment: .bottomTrailing) {
            Button(action: onCardTap) {
                HStack(spacing: 14) {
                    WorkoutIconTile(symbol: icon, size: 48)

                    VStack(alignment: .leading, spacing: 7) {
                        Text(title)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        HStack(spacing: 8) {
                            Text(subtitle)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            IntensityBars(intensity: intensity)
                        }
                    }
                    .padding(.trailing, 54)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 26)
                .frame(maxWidth: .infinity, minHeight: 146, alignment: .leading)
                .background {
                    ZStack {
                        Color(red: 0.045, green: 0.072, blue: 0.064)
                        GeometryReader { geo in
                            Image(imageName)
                                .resizable()
                                .scaledToFill()
                                .frame(width: geo.size.width, height: geo.size.height)
                                .clipped()
                                .opacity(0.68)
                                .overlay(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0.045, green: 0.078, blue: 0.068),
                                            Color(red: 0.045, green: 0.074, blue: 0.065).opacity(0.84),
                                            Color.black.opacity(0.18)
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Theme.mint.opacity(0.42), Color.white.opacity(0.10), Theme.mint.opacity(0.18)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.1
                        )
                )
                .shadow(color: Color.black.opacity(0.55), radius: 18, y: 10)
            }
            .buttonStyle(.plain)

            Button(action: onPlayTap) {
                ZStack {
                    Circle()
                        .fill(Theme.mint)
                        .frame(width: 48, height: 48)
                        .shadow(color: Theme.mint.opacity(0.38), radius: 10, y: 2)
                    Image(systemName: playSymbol)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.black)
                        .offset(x: playSymbol == "play.fill" ? 1.5 : 0)
                }
            }
            .buttonStyle(.plain)
            .padding(16)
            .accessibilityLabel(playLabel)
        }
    }
}

private struct DailyHealthSummaryCard: View {
    let health: HealthDay
    let readinessScore: Int?
    let onTap: () -> Void

    private var sleepValue: String {
        guard let hours = health.sleepHours else { return "—" }
        let totalMinutes = Int((hours * 60).rounded())
        let h = totalMinutes / 60
        let m = totalMinutes % 60
        return "\(h) h \(m) m"
    }

    private var sleepContext: String {
        guard let hours = health.sleepHours else { return "Sleep · Tap to log" }
        if hours >= 7.5 { return "Sleep · High" }
        if hours >= 6.0 { return "Sleep · Usual" }
        return "Sleep · Low"
    }

    private var stepsValue: String {
        guard let steps = health.steps else { return "—" }
        return steps.formatted()
    }

    private var stepsContext: String {
        guard let steps = health.steps else { return "Steps · Tap to log" }
        if steps >= 8_000 { return "Steps · High" }
        if steps >= 4_000 { return "Steps · Active" }
        return "Steps · Light"
    }

    var body: some View {
        let fraction = readinessScore.map { min(1.0, max(0.0, Double($0) / 100.0)) } ?? 0.0
        let ringColor = Theme.readinessColor(readinessScore)

        Button(action: onTap) {
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Theme.cardGradient)

                Image("MountainHeader")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 160, height: 112)
                    .clipped()
                    .opacity(0.24)
                    .mask(
                        LinearGradient(colors: [.clear, .black.opacity(0.7), .black], startPoint: .leading, endPoint: .trailing)
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .allowsHitTesting(false)

                HStack(spacing: 0) {
                    HStack(alignment: .top, spacing: 11) {
                        Image(systemName: "bed.double.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Theme.mint)
                            .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(sleepValue)
                                .font(.system(size: 21, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text(sleepContext)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Rectangle()
                        .fill(Color.white.opacity(0.10))
                        .frame(width: 1, height: 42)
                        .padding(.horizontal, 12)

                    HStack(alignment: .top, spacing: 11) {
                        Image(systemName: "shoeprints.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Theme.mint)
                            .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(stepsValue)
                                .font(.system(size: 21, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Text(stepsContext)
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 18)
                .padding(.top, 20)
                .padding(.bottom, 26)

                if let score = readinessScore {
                    Text("\(score)%")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(ringColor)
                        .padding(.trailing, 14)
                        .padding(.bottom, 9)
                }
            }
            .frame(minHeight: 108)
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )
            .overlay(
                Group {
                    if fraction > 0 {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .trim(from: 0, to: fraction)
                            .stroke(
                                ringColor.opacity(0.80),
                                style: StrokeStyle(lineWidth: 1.75, lineCap: .round)
                            )
                            .shadow(color: ringColor.opacity(0.32), radius: 4)
                    }
                }
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Daily health summary")
        .accessibilityValue(
            "Sleep \(sleepValue), Steps \(stepsValue)" +
            (readinessScore.map { ", Estimated readiness \($0) percent" } ?? ", Readiness unavailable")
        )
    }
}

private struct UpcomingWorkoutDeck: View {
    let items: [TrainingPlanDay]
    let training: TrainingState
    let now: Date
    @Binding var deckOffset: Int
    @Binding var dragTranslation: CGFloat
    let onSelect: (TrainingPlanDay) -> Void

    private let calendar = Calendar.current
    private let cardHeight: CGFloat = 72
    private let stepY: CGFloat = 56

    private var ordered: [TrainingPlanDay] {
        guard !items.isEmpty else { return [] }
        let start = ((deckOffset % items.count) + items.count) % items.count
        return Array(items[start...]) + Array(items[..<start])
    }

    var body: some View {
        let visible = Array(ordered.prefix(3))
        let dragProgress = max(-1.0, min(1.0, Double(-dragTranslation / 64.0)))
        let totalHeight = cardHeight + CGFloat(max(0, visible.count - 1)) * stepY + (visible.count >= 2 ? 18 : 6)

        ZStack(alignment: .top) {
            // Subtle bottom depth plate matching the layered deck mockup
            if visible.count >= 2 {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(red: 0.032, green: 0.044, blue: 0.041).opacity(0.68))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.05), lineWidth: 1)
                    )
                    .frame(height: 36)
                    .scaleEffect(x: 0.86, y: 1.0)
                    .offset(y: CGFloat(visible.count) * stepY - 12)
                    .allowsHitTesting(false)
            }

            ForEach(Array(visible.enumerated()), id: \.element.id) { idx, day in
                let rawDepth = Double(idx) - (dragProgress > 0 ? dragProgress * 0.65 : dragProgress * 0.45)
                let depth = max(0.0, rawDepth)
                let scale = max(0.84, 1.0 - depth * 0.042)
                let opacity = max(0.42, 1.0 - depth * 0.17)
                let yOffset: CGFloat = {
                    let base = CGFloat(idx) * stepY
                    if idx == 0 {
                        return base + dragTranslation * 0.42
                    }
                    return base + dragTranslation * max(0.12, 0.30 - CGFloat(idx) * 0.06)
                }()
                let intensity = training.estimatedIntensity(for: day)

                Button {
                    if idx == 0 {
                        onSelect(day)
                    } else {
                        withAnimation(.interactiveSpring(response: 0.34, dampingFraction: 0.82)) {
                            deckOffset = (deckOffset + idx) % items.count
                        }
                    }
                } label: {
                    HStack(spacing: 13) {
                        WorkoutIconTile(symbol: WorkoutVisuals.icon(for: day, in: training), size: 42)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(day.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)

                            HStack(spacing: 6) {
                                Text("\(day.minutes) min · \(intensity.rawValue)")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                IntensityBars(intensity: intensity)
                            }
                        }

                        Spacer(minLength: 8)

                        HStack(spacing: 4) {
                            Text(dayLabel(day.date))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(idx == 0 ? Theme.mint.opacity(0.92) : Theme.textSecondary)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(height: cardHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.072 - depth * 0.009, green: 0.100 - depth * 0.011, blue: 0.094 - depth * 0.010),
                                        Color(red: 0.036, green: 0.048, blue: 0.045)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .strokeBorder(Color.white.opacity(max(0.04, 0.12 - depth * 0.025)), lineWidth: 1)
                            )
                            .shadow(color: Color.black.opacity(0.48), radius: 12, y: 6)
                    )
                }
                .buttonStyle(.plain)
                .scaleEffect(scale)
                .opacity(opacity)
                .offset(y: yOffset)
                .zIndex(Double(visible.count - idx) + (idx == 0 && dragTranslation < -18 ? -0.5 : 0))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: totalHeight, alignment: .top)
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    guard items.count > 1, abs(value.translation.height) > abs(value.translation.width) else { return }
                    dragTranslation = max(-58, min(58, value.translation.height))
                }
                .onEnded { value in
                    let threshold: CGFloat = 24
                    withAnimation(.interactiveSpring(response: 0.34, dampingFraction: 0.80)) {
                        if value.translation.height < -threshold && items.count > 1 {
                            deckOffset = (deckOffset + 1) % items.count
                        } else if value.translation.height > threshold && items.count > 1 {
                            deckOffset = (deckOffset - 1 + items.count) % items.count
                        }
                        dragTranslation = 0
                    }
                }
        )
        .sensoryFeedback(.selection, trigger: deckOffset)
    }

    private func dayLabel(_ date: Date) -> String {
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}

private struct QuickAdaptiveCheckInSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let onOpenFullHealth: () -> Void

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

                // 1-tap Energy selector
                HStack(spacing: 6) {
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
                            .foregroundStyle(selected ? Color.black : Theme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(selected ? Theme.mint : Color.white.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Sleep stepper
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
                        .foregroundStyle(Color.black)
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
