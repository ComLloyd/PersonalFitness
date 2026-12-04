import SwiftUI
import FitnessCore

enum ActivityPeriod: String, CaseIterable {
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
    @State private var period = ActivityPeriod.month
    @State private var date = Date()
    @State private var mode = ActivityColorMetric.duration
    @State private var selectedDay: Date?
    private let calendar = Calendar.current
    var body: some View {
        let index = ActivityIndex(training: store.data.training, activity: store.data.activity)
        let streak = index.streak(asOf: .now, recoveryDays: store.data.activity.recoveryDays)
        List {
            Section {
                Button("Log activity", systemImage: "plus.circle.fill") { log = true }.font(.headline)
                NavigationLink { ActivityHealthView() } label: { Label("Health & check-ins", systemImage: "heart.text.square") }
            }
            Section("Calendar") {
                Picker("Period", selection: $period) { ForEach(ActivityPeriod.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                ActivityPeriodHeader(period: period, date: $date)
                Picker("Color by", selection: $mode) { ForEach(ActivityColorMetric.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                ActivityHeatmap(index: index, period: period, date: date, mode: mode, metric: store.data.preferences.metric) { day in
                    selectedDay = day
                }
            }
            Section("Consistency") {
                LabeledContent("Current streak", value: "\(streak.current) active days")
                LabeledContent("Longest streak", value: "\(streak.longest) active days")
                LabeledContent("Total active days", value: "\(streak.activeDays)")
                Text("Planned recovery days preserve your streak. Only active days add to its length.").font(.footnote).foregroundStyle(.secondary)
            }
            Section {
                NavigationLink { ActivityReports() } label: { Label("Progress reports", systemImage: "chart.xyaxis.line") }
                if store.data.preferences.showLevels {
                    NavigationLink { ActivityMilestones() } label: { Label("Levels & milestones", systemImage: "medal") }
                }
            }
        }.navigationTitle("Activity")
        .navigationDestination(item: $selectedDay) { day in ActivityDayDetail(date: day) }
        .sheet(isPresented: $log) { NavigationStack { ActivityLogView() } }
    }
}

struct ActivityPeriodHeader: View {
    let period: ActivityPeriod
    @Binding var date: Date
    var body: some View {
        HStack {
            Button { move(-1) } label: { Image(systemName: "chevron.left").padding(6) }.accessibilityLabel("Previous \(period.rawValue)")
            Spacer()
            Text(title).font(.headline)
            Spacer()
            Button { move(1) } label: { Image(systemName: "chevron.right").padding(6) }.accessibilityLabel("Next \(period.rawValue)")
                .disabled(period.interval(date).contains(Date()))
        }.buttonStyle(.borderless)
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
        if let next = Calendar.current.date(byAdding: period.component, value: amount, to: date) { date = min(next, Date()) }
    }
}

private struct ActivityHeatmap: View {
    let index: ActivityIndex, period: ActivityPeriod, date: Date, mode: ActivityColorMetric, metric: Bool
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
            ScrollView(.horizontal) {
                LazyHGrid(rows: Array(repeating: GridItem(.fixed(21), spacing: 4), count: 7), spacing: 4) {
                    blanks
                    ForEach(visible, id: \.self) { day in cell(day, max: maximum, year: true) }
                }.padding(.vertical, 4)
            }.frame(height: 183)
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    Text(index.calendar.veryShortStandaloneWeekdaySymbols[(index.calendar.firstWeekday - 1 + i) % 7]).font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
                }
                blanks
                ForEach(visible, id: \.self) { day in cell(day, max: maximum, year: false) }
            }
        }
        Text("Darker cells indicate more \(mode.rawValue.lowercased()) within this \(period.rawValue.lowercased()). Tap a day for its log.")
            .font(.caption).foregroundStyle(.secondary)
    }
    @ViewBuilder private var blanks: some View {
        let gap = (index.calendar.component(.weekday, from: bounds.start) - index.calendar.firstWeekday + 7) % 7
        ForEach(0..<gap, id: \.self) { _ in Color.clear.frame(height: 1).accessibilityHidden(true) }
    }
    private func cell(_ day: Date, max maximum: Double, year: Bool) -> some View {
        let amount = mode.amount(index.day(day))
        let future = day > Date()
        return Button { onSelect(day) } label: {
            ZStack {
                RoundedRectangle(cornerRadius: year ? 4 : 7).fill(amount == 0 ? Color.secondary.opacity(future ? 0.035 : 0.1) : Color.teal.opacity(0.22 + 0.78 * sqrt(amount / Swift.max(maximum, 0.01))))
                if !year {
                    Text(day.formatted(.dateTime.day())).font(.caption.weight(.medium)).foregroundStyle(future ? .secondary : .primary)
                }
                if index.calendar.isDateInToday(day) { RoundedRectangle(cornerRadius: year ? 4 : 7).strokeBorder(Color.primary, lineWidth: 1.5) }
            }.frame(minWidth: year ? 21 : 24, minHeight: year ? 21 : 34)
        }.buttonStyle(.plain).disabled(future)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityValue(mode == .duration ? "\(ActivityUnits.number(amount)) minutes" : mode == .volume ? "\(ActivityUnits.weight(amount, metric: metric)) lifted" : "\(ActivityUnits.number(amount)) effort out of ten")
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
                    Text(store.data.activity.recoveryDays.contains(day) ? "Planned recovery day" : "No activity logged.").foregroundStyle(.secondary)
                } else {
                    LabeledContent("Active time", value: ActivityUnits.time(total.seconds))
                    if total.ratedMinutes > 0 { LabeledContent("Effort × minutes", value: "\(ActivityUnits.number(total.load))") }
                    if total.volumeKG > 0 { LabeledContent("Weight × repetitions", value: ActivityUnits.weight(total.volumeKG, metric: store.data.preferences.metric)) }
                }
            }
            if !sessions.isEmpty {
                Section("Completed workouts") { ForEach(sessions) { session in NavigationLink(session.title) { ActivitySessionDetail(session: session) } } }
            }
            if !activities.isEmpty {
                Section("Activities") { ForEach(activities) { record in
                    NavigationLink { ActivityRecordDetail(record: record) } label: { Label(record.name, systemImage: record.kind.symbol) }
                } }
            }
            let marks = index.records.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            if !marks.isEmpty {
                Section("Personal records") { ForEach(marks) { mark in Text("\(mark.name) · \(ActivityUnits.performance(mark.value, unit: mark.unit, metric: store.data.preferences.metric))") } }
            }
            Section("Health") {
                ActivityHealthRows(day: store.data.activity.health(on: day))
                NavigationLink("Edit check-in") { ActivityCheckIn(date: day) }
            }
        }.navigationTitle("Day log")
    }
}

struct ActivitySessionDetail: View {
    @EnvironmentObject var store: AppStore
    let session: TrainingSession
    var body: some View {
        List {
            Section {
                LabeledContent("Started", value: session.startedAt.formatted())
                LabeledContent("Active time", value: ActivityUnits.time(session.durationSeconds))
                LabeledContent("Confirmed sets", value: "\(session.sets.count)")
            }
            ForEach(session.sets) { set in
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.data.training.exercise(id: set.exerciseID)?.name ?? set.exerciseID).font(.headline)
                    Text(parts(set).joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }.navigationTitle(session.title)
    }
    private func parts(_ set: TrainingSet) -> [String] {
        var items: [String] = []
        if set.reps > 0 { items.append("\(set.reps) reps") }
        if set.kg > 0 { items.append(ActivityUnits.weight(set.kg, metric: store.data.preferences.metric)) }
        if set.seconds > 0 { items.append(ActivityUnits.time(Double(set.seconds))) }
        if set.meters > 0 { items.append(ActivityUnits.distance(set.meters, metric: store.data.preferences.metric)) }
        items.append("Effort \(set.effort)/10")
        return items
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
                Section("Kilometer splits") { ForEach(Array(stats.kilometerSeconds.enumerated()), id: \.offset) { i, sec in LabeledContent("Kilometer \(i+1)", value: ActivityUnits.pace(sec, meters: 1000, metric: true)) } }
            }
            if !record.heart.isEmpty {
                Section("Measured heart rate") {
                    let pulse = record.heart.map(\.bpm)
                    LabeledContent("Average", value: "\(Int((pulse.reduce(0,+) / Double(pulse.count)).rounded())) bpm")
                    if let counts = store.data.activity.zoneCounts(for: record) {
                        ForEach(0..<5, id: \.self) { i in LabeledContent("Zone \(i+1)", value: "\(counts[i]) samples") }
                    } else { NavigationLink("Set zone boundaries") { ActivityHealthView() } }
                }
            }
            Button("Delete activity", role: .destructive) { delete = true }
        }.navigationTitle(record.name)
        .confirmationDialog("Delete this activity and its recorded route?", isPresented: $delete) {
            Button("Delete activity", role: .destructive) {
                if store.update({ $0.activity.records.removeAll { $0.id == record.id } }) { dismiss() }
            }
        }
    }
}
