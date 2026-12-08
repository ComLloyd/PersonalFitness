import SwiftUI
import FitnessCore

enum ActivityPeriod: String, CaseIterable, Hashable {
    case ninetyDays = "Last 90 Days"
    case week = "Week"
    case month = "Month"
    case year = "Year"

    var component: Calendar.Component {
        switch self {
        case .ninetyDays: return .month
        case .week: return .weekOfYear
        case .month: return .month
        case .year: return .year
        }
    }

    func interval(_ date: Date, in calendar: Calendar = .current) -> DateInterval {
        if self == .ninetyDays {
            let endDay = calendar.startOfDay(for: date)
            let end = calendar.date(byAdding: .day, value: 1, to: endDay) ?? endDay
            let start = calendar.date(byAdding: .day, value: -90, to: endDay) ?? endDay
            return DateInterval(start: start, end: end)
        }
        return calendar.dateInterval(of: component, for: date) ?? DateInterval(start: date, duration: 0)
    }
}

private enum ActivityColorMetric: String, CaseIterable {
    case duration = "Duration", volume = "Volume", intensity = "Intensity"
    func amount(_ value: ActivityDayTotals) -> Double {
        switch self { case .duration: return value.seconds / 60; case .volume: return value.volumeKG; case .intensity: return value.effort ?? 0 }
    }
}

struct ActivityView: View {
    @EnvironmentObject var store: AppStore
    @State private var log = false
    @State private var period = ActivityPeriod.ninetyDays
    @State private var date = Date()
    @State private var mode = ActivityColorMetric.duration
    @State private var selectedDay: Date?
    @State private var showingReports = false
    @State private var showingWeeklyReport = false
    @State private var showingHealth = false
    @State private var showingWrapped = false
    @State private var showingMilestones = false
    @State private var selectedRecap: TrainingSession?

    var body: some View {
        let index = ActivityIndex(training: store.data.training, activity: store.data.activity)
        let streak = index.streak(asOf: .now, recoveryDays: store.data.activity.recoveryDays)
        let recoveryDays = store.data.activity.recoveryDays
        let yearSummary = index.summary(in: ActivityPeriod.year.interval(date))
        let weekSummary = index.summary(in: ActivityPeriod.week.interval(.now))
        let recentSessions = Array(store.data.training.history.sorted { $0.startedAt > $1.startedAt }.prefix(5))
        let metric = store.data.preferences.metric

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 175, opacity: 0.62)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    // Editorial Header: Activity title + 1-tap Log + Tools menu
                    HStack(alignment: .center, spacing: 10) {
                        Text("Activity")
                            .font(.system(size: 36, weight: .bold, design: .serif))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Button { log = true } label: {
                            EditorialIconButton(symbol: "plus")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Log activity")

                        Menu {
                            Button { log = true } label: { Label("Log Activity", systemImage: "plus.circle") }
                            Button { showingWeeklyReport = true } label: { Label("Weekly Report & Challenges", systemImage: "chart.bar.doc.horizontal") }
                            Button { showingReports = true } label: { Label("Progress Reports & Records", systemImage: "chart.xyaxis.line") }
                            if yearSummary.active {
                                Button { showingWrapped = true } label: { Label("\(date.formatted(.dateTime.year())) Fitness Wrapped", systemImage: "sparkles") }
                            }
                            if store.data.preferences.showLevels {
                                Button { showingMilestones = true } label: { Label("Levels & Milestones", systemImage: "medal") }
                            }
                            Button { showingHealth = true } label: { Label("Apple Health & Check-Ins", systemImage: "heart.text.square") }
                            Divider()
                            Menu("Color Heatmap By") {
                                ForEach(ActivityColorMetric.allCases, id: \.self) { m in
                                    Button {
                                        mode = m
                                    } label: {
                                        if mode == m {
                                            Label(m.rawValue, systemImage: "checkmark")
                                        } else {
                                            Text(m.rawValue)
                                        }
                                    }
                                }
                            }
                        } label: {
                            EditorialIconButton(symbol: "ellipsis")
                        }
                        .accessibilityLabel("Activity tools")
                    }
                    .padding(.top, 38)

                    // Card 1: Streak Card (matches approved Activity mockup)
                    ZStack(alignment: .bottomTrailing) {
                        streakSparkline(index: index)
                            .frame(width: 175, height: 64)
                            .padding(.trailing, 8)
                            .padding(.bottom, 6)
                            .allowsHitTesting(false)

                        HStack(spacing: 0) {
                            HStack(spacing: 14) {
                                Image(systemName: "flame.fill")
                                    .font(.system(size: 34, weight: .semibold))
                                    .foregroundStyle(Theme.mint)
                                    .shadow(color: Theme.mint.opacity(0.30), radius: 10)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Streak")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(Theme.textSecondary)
                                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                                        Text("\(streak.current)")
                                            .font(.system(size: 36, weight: .bold).monospacedDigit())
                                            .foregroundStyle(Theme.textPrimary)
                                        Text(streak.current == 1 ? "day" : "days")
                                            .font(.subheadline)
                                            .foregroundStyle(Theme.textSecondary)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Rectangle()
                                .fill(Theme.border)
                                .frame(width: 1, height: 48)
                                .padding(.horizontal, 16)

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Best")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Theme.textSecondary)
                                HStack(alignment: .firstTextBaseline, spacing: 4) {
                                    Text("\(streak.longest)")
                                        .font(.system(size: 22, weight: .bold).monospacedDigit())
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(streak.longest == 1 ? "day" : "days")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 22)
                    }
                    .glassCard(cornerRadius: 24, highlighted: true)

                    // Card 2: Last 90 Days Heatmap Card (matches approved Activity mockup)
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 10) {
                            Image(systemName: "calendar")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                                .frame(width: 30, height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Theme.mintTint)
                                )

                            Menu {
                                ForEach(ActivityPeriod.allCases, id: \.self) { p in
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.2)) { period = p }
                                    } label: {
                                        if period == p {
                                            Label(p.rawValue, systemImage: "checkmark")
                                        } else {
                                            Text(p.rawValue)
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(periodLabel)
                                        .font(.headline.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Image(systemName: "chevron.down")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }

                            Spacer()

                            HStack(spacing: 8) {
                                Button { movePeriod(-1) } label: {
                                    Image(systemName: "chevron.left")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Theme.textPrimary)
                                        .frame(width: 32, height: 32)
                                        .background(Circle().fill(Theme.subtleFill))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Previous \(period.rawValue)")

                                let atPresent = Calendar.current.isDateInToday(date) || period.interval(date).contains(Date())
                                Button { movePeriod(1) } label: {
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(atPresent ? Theme.textTertiary : Theme.textPrimary)
                                        .frame(width: 32, height: 32)
                                        .background(Circle().fill(Theme.subtleFill))
                                }
                                .buttonStyle(.plain)
                                .disabled(atPresent)
                                .accessibilityLabel("Next \(period.rawValue)")
                            }
                        }

                        if period == .ninetyDays {
                            NinetyDayHeatmapGrid(
                                index: index,
                                endDate: date,
                                mode: mode
                            ) { day in
                                selectedDay = day
                            }
                        } else {
                            ActivityHeatmap(
                                index: index,
                                recoveryDays: recoveryDays,
                                period: period,
                                date: date,
                                mode: mode,
                                metric: store.data.preferences.metric
                            ) { day in
                                selectedDay = day
                            }
                        }

                        // Compact Legend: Less □□□□□ More   □ Today
                        HStack(spacing: 8) {
                            Text("Less")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                            HStack(spacing: 4) {
                                ForEach([0.0, 0.25, 0.5, 0.75, 1.0], id: \.self) { level in
                                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                        .fill(level == 0 ? Theme.subtleFill : Theme.mint.opacity(0.22 + 0.74 * level))
                                        .frame(width: 13, height: 13)
                                }
                            }
                            Text("More")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)

                            Spacer()

                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                    .strokeBorder(Theme.mint, lineWidth: 1.5)
                                    .frame(width: 13, height: 13)
                                Text("Today")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                    .padding(18)
                    .glassCard(cornerRadius: 24)

                    // This Week Summary Strip
                    HStack(spacing: 10) {
                        weekStatTile(
                            title: "Sessions",
                            value: "\(weekSummary.sessions)",
                            detail: "this week"
                        )
                        weekStatTile(
                            title: "Active Time",
                            value: "\(Int((weekSummary.seconds / 60).rounded()))",
                            detail: "minutes"
                        )
                        let volDisplay = metric ? weekSummary.volumeKG : weekSummary.volumeKG * 2.20462262
                        weekStatTile(
                            title: "Volume",
                            value: volDisplay >= 1000 ? String(format: "%.1fk", volDisplay / 1000) : "\(Int(volDisplay.rounded()))",
                            detail: metric ? "kg lifted" : "lb lifted"
                        )
                    }

                    // Weekly Report & Progress Insights Shortcuts
                    HStack(spacing: 10) {
                        Button { showingWeeklyReport = true } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "chart.bar.doc.horizontal")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.mint)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Weekly Report")
                                        .font(.system(size: 14, weight: .semibold, design: .serif))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("Trends & goals")
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                            }
                            .padding(13)
                            .glassCard(cornerRadius: 16)
                        }
                        .buttonStyle(.plain)

                        Button { showingReports = true } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "trophy")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.mint)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Records")
                                        .font(.system(size: 14, weight: .semibold, design: .serif))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("PRs & totals")
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                            }
                            .padding(13)
                            .glassCard(cornerRadius: 16)
                        }
                        .buttonStyle(.plain)
                    }

                    // Recent Sessions Timeline (matching Today's editorial rows)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            EditorialSectionKicker(title: "Recent Sessions")
                            Spacer()
                            Button("Log Activity") { log = true }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                                .buttonStyle(.plain)
                        }

                        if recentSessions.isEmpty {
                            HStack(spacing: 12) {
                                Image(systemName: "figure.strengthtraining.traditional")
                                    .font(.title3)
                                    .foregroundStyle(Theme.mint)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("No sessions logged yet")
                                        .font(.system(size: 16, weight: .semibold, design: .serif))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("Complete a workout from Today or tap + to log a run, walk, or ride.")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .glassCard(cornerRadius: 18)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(recentSessions.enumerated()), id: \.element.id) { idx, session in
                                    Button { selectedRecap = session } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "dumbbell.fill")
                                                .font(.system(size: 16, weight: .medium))
                                                .foregroundStyle(Theme.mint)
                                                .frame(width: 28)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(session.title)
                                                    .font(.system(size: 17, weight: .semibold, design: .serif))
                                                    .foregroundStyle(Theme.textPrimary)
                                                    .lineLimit(1)
                                                let mins = max(1, Int((session.durationSeconds / 60).rounded()))
                                                Text("\(session.startedAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))  •  \(mins) min  •  \(session.sets.count) sets")
                                                    .font(.caption)
                                                    .foregroundStyle(Theme.textSecondary)
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(Theme.textTertiary)
                                        }
                                        .padding(.vertical, 12)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)

                                    if idx < recentSessions.count - 1 {
                                        EditorialHairline()
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, Theme.tabBarClearance + 20)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $selectedDay) { day in ActivityDayDetail(date: day) }
        .navigationDestination(item: $selectedRecap) { session in TrainingRecap(session: session) }
        .navigationDestination(isPresented: $showingWeeklyReport) { WeeklyReportView() }
        .navigationDestination(isPresented: $showingReports) { ActivityReports() }
        .navigationDestination(isPresented: $showingHealth) { ActivityHealthView() }
        .navigationDestination(isPresented: $showingWrapped) { ActivityWrappedView(date: date) }
        .navigationDestination(isPresented: $showingMilestones) { ActivityMilestones() }
        .sheet(isPresented: $log) {
            NavigationStack { ActivityLogView() }
                .tint(Theme.mint)
        }
    }

    private func weekStatTile(title: String, value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .serif).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .glassCard(cornerRadius: 16)
    }

    private var periodLabel: String {
        switch period {
        case .ninetyDays: return "Last 90 Days"
        case .week: return "Week"
        case .month: return date.formatted(.dateTime.month(.abbreviated).year())
        case .year: return date.formatted(.dateTime.year())
        }
    }

    private func movePeriod(_ amount: Int) {
        let cal = Calendar.current
        if period == .ninetyDays {
            if let next = cal.date(byAdding: .day, value: amount * 30, to: date) {
                date = min(next, Date())
            }
        } else if let next = cal.date(byAdding: period.component, value: amount, to: date) {
            date = min(next, Date())
        }
    }

    /// Subtle ascending mint sparkline representing recent 8-week consistency trend inside the Streak card.
    private func streakSparkline(index: ActivityIndex) -> some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var buckets: [Double] = []
        for week in stride(from: 7, through: 0, by: -1) {
            var count = 0.0
            for d in 0..<7 {
                if let day = cal.date(byAdding: .day, value: -(week * 7 + d), to: today),
                   index.day(day).active {
                    count += 1
                }
            }
            buckets.append(count)
        }
        let maxVal = max(1, buckets.max() ?? 1)
        let normalized = buckets.allSatisfy({ $0 == 0 })
            ? [0.10, 0.16, 0.24, 0.20, 0.36, 0.42, 0.62, 0.85]
            : buckets.map { max(0.08, $0 / maxVal) }

        return Canvas { ctx, size in
            guard normalized.count >= 2 else { return }
            let stepX = size.width / CGFloat(normalized.count - 1)
            var line = Path()
            for (i, val) in normalized.enumerated() {
                let pt = CGPoint(x: CGFloat(i) * stepX, y: size.height * (1 - CGFloat(val) * 0.85))
                if i == 0 { line.move(to: pt) } else { line.addLine(to: pt) }
            }
            var fill = line
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()

            ctx.fill(
                fill,
                with: .linearGradient(
                    Gradient(colors: [Theme.mint.opacity(0.22), Color.clear]),
                    startPoint: CGPoint(x: size.width * 0.5, y: 0),
                    endPoint: CGPoint(x: size.width * 0.5, y: size.height)
                )
            )
            ctx.stroke(
                line,
                with: .linearGradient(
                    Gradient(colors: [Theme.mint.opacity(0.25), Theme.mint.opacity(0.9)]),
                    startPoint: CGPoint(x: 0, y: size.height),
                    endPoint: CGPoint(x: size.width, y: 0)
                ),
                style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)
            )
        }
    }
}

/// Crisp 13×7 unnumbered rounded-square heatmap grid for Last 90 Days matching the approved Activity mockup.
private struct NinetyDayHeatmapGrid: View {
    let index: ActivityIndex
    let endDate: Date
    let mode: ActivityColorMetric
    let onSelect: (Date) -> Void

    private var gridDays: [Date] {
        let cal = index.calendar
        let end = cal.startOfDay(for: endDate)
        return (0..<91).compactMap { offset in
            cal.date(byAdding: .day, value: -(90 - offset), to: end)
        }
    }

    var body: some View {
        let days = gridDays
        let maxVal = days.map { mode.amount(index.day($0)) }.max() ?? 0
        let columns = 13
        let rows = 7

        GeometryReader { proxy in
            let spacing: CGFloat = 4.5
            let cellSize = max(14, (proxy.size.width - spacing * CGFloat(columns - 1)) / CGFloat(columns))

            VStack(spacing: spacing) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: spacing) {
                        ForEach(0..<columns, id: \.self) { col in
                            let idx = col * rows + row
                            if idx < days.count {
                                let day = days[idx]
                                let summary = index.day(day)
                                let isToday = index.calendar.isDateInToday(day)
                                let level = maxVal > 0 ? min(1, mode.amount(summary) / maxVal) : 0
                                let fill: Color = summary.active
                                    ? Theme.mint.opacity(0.25 + 0.72 * level)
                                    : Color.white.opacity(0.065)

                                Button { onSelect(day) } label: {
                                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                        .fill(fill)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                                .strokeBorder(isToday ? Theme.mint : Color.clear, lineWidth: isToday ? 1.8 : 0)
                                        )
                                        .shadow(color: isToday ? Theme.mint.opacity(0.45) : .clear, radius: 5)
                                        .frame(width: cellSize, height: cellSize)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(day.formatted(date: .abbreviated, time: .omitted))
                            }
                        }
                    }
                }
            }
        }
        .frame(height: 174)
    }
}

struct ActivityPeriodHeader: View {
    let period: ActivityPeriod
    @Binding var date: Date

    var body: some View {
        HStack {
            Button { move(-1) } label: {
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.mint)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.subtleFill))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous \(period.rawValue)")

            Spacer()
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Spacer()

            Button { move(1) } label: {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(period.interval(date).contains(Date()) ? Theme.textTertiary : Theme.mint)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.subtleFill))
            }
            .buttonStyle(.plain)
            .disabled(period.interval(date).contains(Date()))
            .accessibilityLabel("Next \(period.rawValue)")
        }
    }

    private var title: String {
        switch period {
        case .ninetyDays: return "Last 90 Days"
        case .week:
            let bounds = period.interval(date)
            let end = Calendar.current.date(byAdding: .day, value: -1, to: bounds.end) ?? bounds.end
            return bounds.start.formatted(.dateTime.month(.abbreviated).day()) + " – " + end.formatted(.dateTime.month(.abbreviated).day().year())
        case .month: return date.formatted(.dateTime.month(.wide).year())
        case .year: return date.formatted(.dateTime.year())
        }
    }

    private func move(_ amount: Int) {
        if let next = Calendar.current.date(byAdding: period.component, value: amount, to: date) {
            date = min(next, Date())
        }
    }
}

private struct ActivityHeatmap: View {
    let index: ActivityIndex
    let recoveryDays: Set<Date>
    let period: ActivityPeriod
    let date: Date
    let mode: ActivityColorMetric
    let metric: Bool
    let onSelect: (Date) -> Void

    private var bounds: DateInterval { period.interval(date) }
    private var days: [Date] {
        let number = index.calendar.dateComponents([.day], from: bounds.start, to: bounds.end).day ?? 0
        return (0..<number).compactMap { index.calendar.date(byAdding: .day, value: $0, to: bounds.start) }
    }

    var body: some View {
        let visible = days
        let maximum = visible.map { mode.amount(index.day($0)) }.max() ?? 0
        if period == .year {
            let monthColumns = yearMonthHeaders(visible: visible)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 0) {
                            ForEach(monthColumns, id: \.column) { marker in
                                Text(marker.label)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(Theme.textTertiary)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .frame(width: max(24, CGFloat(marker.span) * 17.5), alignment: .leading)
                            }
                        }
                        .padding(.leading, 18)

                        HStack(alignment: .top, spacing: 4) {
                            VStack(spacing: 3.5) {
                                ForEach(0..<7, id: \.self) { row in
                                    let symbol = [1, 3, 5].contains(row)
                                        ? index.calendar.veryShortStandaloneWeekdaySymbols[(index.calendar.firstWeekday - 1 + row) % 7]
                                        : ""
                                    Text(symbol)
                                        .font(.system(size: 8.5, weight: .medium))
                                        .foregroundStyle(Theme.textTertiary)
                                        .frame(width: 12, height: 14)
                                }
                            }
                            .accessibilityHidden(true)

                            LazyHGrid(rows: Array(repeating: GridItem(.fixed(14), spacing: 3.5), count: 7), spacing: 3.5) {
                                blanks
                                ForEach(visible, id: \.self) { day in
                                    cell(day, max: maximum, year: true)
                                        .id(index.calendar.startOfDay(for: day))
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.trailing, 18)
                }
                .frame(height: 142)
                .onAppear {
                    let padded = Date().addingTimeInterval(21 * 86_400)
                    let lastDay = bounds.end.addingTimeInterval(-86_400)
                    let target = index.calendar.startOfDay(for: min(padded, lastDay))
                    proxy.scrollTo(target, anchor: .trailing)
                }
            }
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    Text(index.calendar.veryShortStandaloneWeekdaySymbols[(index.calendar.firstWeekday - 1 + i) % 7])
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.textTertiary)
                        .accessibilityHidden(true)
                }
                blanks
                ForEach(visible, id: \.self) { day in
                    cell(day, max: maximum, year: false)
                }
            }
        }
    }

    @ViewBuilder private var blanks: some View {
        let gap = (index.calendar.component(.weekday, from: bounds.start) - index.calendar.firstWeekday + 7) % 7
        ForEach(0..<gap, id: \.self) { _ in Color.clear.frame(height: 1).accessibilityHidden(true) }
    }

    private struct MonthMarker {
        let column: Int
        let label: String
        let span: Int
    }

    private func yearMonthHeaders(visible: [Date]) -> [MonthMarker] {
        guard !visible.isEmpty else { return [] }
        let gap = (index.calendar.component(.weekday, from: bounds.start) - index.calendar.firstWeekday + 7) % 7
        let totalCols = (gap + visible.count + 6) / 7
        var starts: [(Int, String)] = []
        var lastMonth = -1
        for (i, d) in visible.enumerated() {
            let m = index.calendar.component(.month, from: d)
            if m != lastMonth {
                lastMonth = m
                let col = (gap + i) / 7
                if starts.last?.0 != col {
                    starts.append((col, index.calendar.shortMonthSymbols[m - 1]))
                }
            }
        }
        return starts.indices.map { idx in
            let startCol = starts[idx].0
            let nextCol = idx + 1 < starts.count ? starts[idx + 1].0 : totalCols
            return MonthMarker(column: startCol, label: starts[idx].1, span: max(1, nextCol - startCol))
        }
    }

    private func cell(_ day: Date, max maximum: Double, year: Bool) -> some View {
        let startDay = index.calendar.startOfDay(for: day)
        let totals = index.day(startDay)
        let amount = mode.amount(totals)
        let future = startDay > index.calendar.startOfDay(for: Date())
        let isRecovery = !totals.active && recoveryDays.contains(startDay) && !future
        let isToday = index.calendar.isDateInToday(startDay)
        let corner: CGFloat = year ? 3.5 : 9

        let fillColor: Color = {
            if future { return Color.white.opacity(0.025) }
            if amount > 0 {
                let ratio = sqrt(amount / Swift.max(maximum, 0.01))
                return Theme.mint.opacity(0.24 + 0.72 * ratio)
            }
            if isRecovery { return Theme.mint.opacity(0.06) }
            return Color.white.opacity(0.065)
        }()

        return Button { onSelect(startDay) } label: {
            ZStack {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(fillColor)
                if isRecovery {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .strokeBorder(Theme.mint.opacity(0.36), lineWidth: 0.9)
                }
                if !year {
                    Text(startDay.formatted(.dateTime.day()))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(future ? Theme.textTertiary : (amount > maximum * 0.55 && amount > 0 ? Theme.onAccent : Theme.textPrimary))
                }
                if isToday {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .strokeBorder(Color.white, lineWidth: year ? 1.2 : 1.6)
                }
            }
            .frame(minWidth: year ? 14 : 26, minHeight: year ? 14 : 36)
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel(startDay.formatted(date: .complete, time: .omitted))
        .accessibilityValue(
            isRecovery
                ? "Planned recovery day"
                : mode == .duration
                    ? "\(ActivityUnits.number(amount)) minutes"
                    : mode == .volume
                        ? "\(ActivityUnits.weight(amount, metric: metric)) lifted"
                        : "\(ActivityUnits.number(amount)) effort out of ten"
        )
    }
}

struct ActivityDayDetail: View {
    @EnvironmentObject var store: AppStore
    let date: Date
    var body: some View {
        let day = Calendar.current.startOfDay(for: date)
        let sessions = store.data.training.history.filter { Calendar.current.isDate($0.startedAt, inSameDayAs: day) }
        let activities = store.data.activity.records.filter { Calendar.current.isDate($0.start, inSameDayAs: day) }
        let index = ActivityIndex(training: store.data.training, activity: store.data.activity)
        let total = index.day(day)
        List {
            Section(day.formatted(date: .complete, time: .omitted)) {
                if !total.active {
                    Text(store.data.activity.recoveryDays.contains(day) ? "Planned recovery day" : "No activity logged.")
                        .foregroundStyle(.secondary)
                } else {
                    LabeledContent("Active time", value: ActivityUnits.time(total.seconds))
                    if total.ratedMinutes > 0 { LabeledContent("Effort × minutes", value: "\(ActivityUnits.number(total.load))") }
                    if total.volumeKG > 0 { LabeledContent("Weight × repetitions", value: ActivityUnits.weight(total.volumeKG, metric: store.data.preferences.metric)) }
                }
            }
            if !sessions.isEmpty {
                Section("Completed workouts") {
                    ForEach(sessions) { session in NavigationLink(session.title) { ActivitySessionDetail(session: session) } }
                }
            }
            if !activities.isEmpty {
                Section("Activities") {
                    ForEach(activities) { record in
                        NavigationLink { ActivityRecordDetail(record: record) } label: { Label(record.name, systemImage: record.kind.symbol) }
                    }
                }
            }
            let marks = index.records.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            if !marks.isEmpty {
                Section("Personal records") {
                    ForEach(marks) { mark in
                        Text("\(mark.name) · \(ActivityUnits.performance(mark.value, unit: mark.unit, metric: store.data.preferences.metric))")
                    }
                }
            }
            Section("Health") {
                ActivityHealthRows(day: store.data.activity.health(on: day))
                NavigationLink("Edit check-in") { ActivityCheckIn(date: day) }
            }
        }
        .darkListStyle()
        .navigationTitle("Day log")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ActivitySessionDetail: View {
    @EnvironmentObject var store: AppStore
    let session: TrainingSession
    var body: some View {
        TrainingRecap(session: session)
    }
}

struct ActivityRecordDetail: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State private var delete = false
    let record: ActivityRecord
    var body: some View {
        let stats = RouteSummary(record.route)
        let metric = store.data.preferences.metric
        List {
            Section(record.start.formatted()) {
                LabeledContent("Duration", value: ActivityUnits.time(record.duration))
                if let meters = record.meters, meters > 0 {
                    LabeledContent("Distance", value: ActivityUnits.distance(meters, metric: metric))
                    LabeledContent("Average pace", value: ActivityUnits.pace(record.duration, meters: meters, metric: metric))
                }
                if let effort = record.effort { LabeledContent("Perceived effort", value: "\(effort) / 10") }
                if let ascent = stats.ascent { LabeledContent("Estimated ascent", value: "\(ActivityUnits.number(metric ? ascent : ascent * 3.28084)) \(metric ? "m" : "ft")") }
            }
            if record.route.count >= 2 { Section("GPS route") { ActivityRoutePlot(points: record.route).frame(height: 220) } }
            if !stats.kilometerSeconds.isEmpty {
                Section("Kilometer splits") {
                    ForEach(Array(stats.kilometerSeconds.enumerated()), id: \.offset) { i, sec in
                        LabeledContent("Kilometer \(i + 1)", value: ActivityUnits.pace(sec, meters: 1000, metric: true))
                    }
                }
            }
            if !record.heart.isEmpty {
                Section("Measured heart rate") {
                    let pulse = record.heart.map(\.bpm)
                    LabeledContent("Average", value: "\(Int((pulse.reduce(0, +) / Double(pulse.count)).rounded())) bpm")
                    if let counts = store.data.activity.zoneCounts(for: record) {
                        ForEach(0..<5, id: \.self) { i in LabeledContent("Zone \(i + 1)", value: "\(counts[i]) samples") }
                    } else { NavigationLink("Set zone boundaries") { ActivityHealthView() } }
                }
            }
            Button("Delete activity", role: .destructive) { delete = true }
        }
        .darkListStyle()
        .navigationTitle(record.name)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete this activity and its recorded route?", isPresented: $delete) {
            Button("Delete activity", role: .destructive) {
                if store.update({ $0.activity.records.removeAll { $0.id == record.id } }) { dismiss() }
            }
        }
    }
}
