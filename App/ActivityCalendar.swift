import SwiftUI
import FitnessCore

enum ActivityPeriod: String, CaseIterable, Hashable {
    case week = "Week", month = "Month", year = "Year"
    var component: Calendar.Component {
        switch self { case .week: return .weekOfYear; case .month: return .month; case .year: return .year }
    }
    func interval(_ date: Date, in calendar: Calendar = .current) -> DateInterval {
        calendar.dateInterval(of: component, for: date) ?? DateInterval(start: date, duration: 0)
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
    @State private var period = ActivityPeriod.year
    @State private var date = Date()
    @State private var mode = ActivityColorMetric.duration
    @State private var selectedDay: Date?

    var body: some View {
        let index = ActivityIndex(training: store.data.training, activity: store.data.activity)
        let streak = index.streak(asOf: .now, recoveryDays: store.data.activity.recoveryDays)
        let recoveryDays = store.data.activity.recoveryDays
        let yearSummary = index.summary(in: ActivityPeriod.year.interval(date))

        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    // Header + quick actions
                    HStack(alignment: .center) {
                        Text("Activity")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        HStack(spacing: 8) {
                            NavigationLink { ActivityHealthView() } label: {
                                Image(systemName: "heart.text.square")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Theme.mint)
                                    .frame(width: 38, height: 38)
                                    .background(
                                        Circle()
                                            .fill(Color.white.opacity(0.06))
                                            .overlay(Circle().strokeBorder(Theme.border, lineWidth: 1))
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Health and check-ins")

                            Button { log = true } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "plus")
                                        .font(.caption.weight(.bold))
                                    Text("Log")
                                        .font(.caption.weight(.bold))
                                }
                                .foregroundStyle(Color.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(Theme.mint))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Log activity")
                        }
                    }

                    // Centerpiece GitHub-style Activity Heatmap Card
                    VStack(alignment: .leading, spacing: 14) {
                        SegmentedGlassControl(selection: $period) { $0.rawValue }

                        ActivityPeriodHeader(period: period, date: $date)

                        // Metric coloring pills
                        HStack(spacing: 8) {
                            ForEach(ActivityColorMetric.allCases, id: \.self) { m in
                                let active = mode == m
                                Button {
                                    withAnimation(.easeInOut(duration: 0.18)) { mode = m }
                                } label: {
                                    Text(m.rawValue)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(active ? Color.black : Theme.textSecondary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(
                                            Capsule()
                                                .fill(active ? Theme.mint : Color.white.opacity(0.06))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                        }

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

                        // Compact legend
                        HStack(spacing: 8) {
                            Text("Less")
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                            HStack(spacing: 3) {
                                ForEach([0.0, 0.25, 0.5, 0.75, 1.0], id: \.self) { level in
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(level == 0 ? Color.white.opacity(0.07) : Theme.mint.opacity(0.22 + 0.74 * level))
                                        .frame(width: 11, height: 11)
                                }
                            }
                            Text("More")
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                            Spacer()
                            HStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 3)
                                    .strokeBorder(Theme.mint.opacity(0.45), lineWidth: 1)
                                    .frame(width: 11, height: 11)
                                Text("Recovery")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        }
                    }
                    .padding(16)
                    .glassCard(cornerRadius: 22, highlighted: true)

                    // Consistency Streaks Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "flame.fill")
                                .foregroundStyle(LinearGradient(colors: [Theme.emberBright, Theme.emberMid], startPoint: .top, endPoint: .bottom))
                            Text("Consistency")
                                .font(.headline)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text("\(streak.preservedRestDays) recovery days preserved")
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                        }

                        HStack(spacing: 10) {
                            streakStat("Current streak", "\(streak.current)", unit: "days")
                            streakStat("Longest", "\(streak.longest)", unit: "days")
                            streakStat("Active days", "\(streak.activeDays)", unit: "total")
                        }

                        Text("Planned recovery days preserve your streak without encouraging excessive exercise.")
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .padding(16)
                    .glassCard(cornerRadius: 20)

                    // Reports, Wrapped & Milestones
                    VStack(spacing: 10) {
                        NavigationLink { ActivityReports() } label: {
                            activityNavRow(
                                icon: "chart.xyaxis.line",
                                title: "Progress reports & records",
                                subtitle: "Weekly/monthly comparisons, strength & pace trends"
                            )
                        }
                        .buttonStyle(.plain)

                        if yearSummary.active {
                            NavigationLink { ActivityWrappedView(date: date) } label: {
                                activityNavRow(
                                    icon: "sparkles.rectangle.stack.fill",
                                    title: "\(date.formatted(.dateTime.year())) Fitness Wrapped",
                                    subtitle: "Animated highlights from your recorded year"
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        if store.data.preferences.showLevels {
                            NavigationLink { ActivityMilestones() } label: {
                                activityNavRow(
                                    icon: "medal.fill",
                                    title: "Levels & milestones",
                                    subtitle: "Strength and endurance achievements from logged work"
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        NavigationLink { ActivityHealthView() } label: {
                            activityNavRow(
                                icon: "heart.text.square.fill",
                                title: "Health & daily check-ins",
                                subtitle: "Apple Health sync, XML import & heart-rate zones"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, Theme.tabBarClearance)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $selectedDay) { day in ActivityDayDetail(date: day) }
        .sheet(isPresented: $log) {
            NavigationStack { ActivityLogView() }
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
        }
    }

    private func streakStat(_ title: String, _ value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                Text(unit)
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.05)))
    }

    private func activityNavRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            WorkoutIconTile(symbol: icon, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                Text(subtitle).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textTertiary)
        }
        .padding(14)
        .glassCard(cornerRadius: 18)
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
                    .background(Circle().fill(Color.white.opacity(0.06)))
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
                    .background(Circle().fill(Color.white.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .disabled(period.interval(date).contains(Date()))
            .accessibilityLabel("Next \(period.rawValue)")
        }
    }

    private var title: String {
        switch period {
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
                        .foregroundStyle(future ? Theme.textTertiary : (amount > maximum * 0.55 && amount > 0 ? Color.black : Theme.textPrimary))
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
