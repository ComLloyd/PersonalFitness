import SwiftUI
import Charts
import FitnessCore

struct ActivityReports: View {
    @EnvironmentObject var store: AppStore
    @State private var period = ActivityPeriod.week
    @State private var date = Date()
    @State private var endurance = ActivityKind.run
    private var metric: Bool { store.data.preferences.metric }
    var body: some View {
        let index = ActivityIndex(training: store.data.training, activity: store.data.activity)
        let interval = period.interval(date)
        let dates = index.totals.keys.filter { $0 >= interval.start && $0 < interval.end }.sorted()
        let total = index.summary(in: interval)
        let previousDate = Calendar.current.date(byAdding: period.component, value: -1, to: interval.start) ?? interval.start
        let priorPeriod = period.interval(previousDate)
        let previous = index.summary(in: priorPeriod)
        let workouts = store.data.training.history.filter { $0.startedAt >= interval.start && $0.startedAt < interval.end }
        let exercises = Set(workouts.flatMap(\.sets).map(\.exerciseID)).compactMap { store.data.training.exercise(id: $0) }.sorted { $0.name < $1.name }
        let marks = index.records.filter { $0.date >= interval.start && $0.date < interval.end }
        List {
            Section {
                Picker("Report period", selection: $period) { ForEach(ActivityPeriod.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                ActivityPeriodHeader(period: period, date: $date)
                if period == .year, total.active {
                    NavigationLink { ActivityWrappedView(date: date) } label: { Label("Your Fitness Wrapped", systemImage: "sparkles.rectangle.stack") }
                }
            }
            Section("Activity over time") {
                if !dates.isEmpty {
                    Chart(dates, id: \.self) { key in
                        BarMark(x: .value("Date", key, unit: period == .year ? .month : .day), y: .value("Active minutes", index.day(key).seconds / 60))
                            .foregroundStyle(.teal)
                    }.frame(height: 155)
                    LabeledContent("Active days", value: "\(dates.count)")
                    LabeledContent("Completed workouts", value: "\(total.sessions)")
                    LabeledContent("Other activities", value: "\(total.activities)")
                } else { Text("No completed activity in this period.").foregroundStyle(.secondary) }
            }
            Section("Compared with the previous \(period.rawValue.lowercased())") {
                comparison("Active time", ActivityUnits.time(total.seconds), ActivityUnits.time(previous.seconds))
                comparison("Weight × reps", ActivityUnits.weight(total.volumeKG, metric: metric), ActivityUnits.weight(previous.volumeKG, metric: metric))
                comparison("Distance logged", ActivityUnits.distance(total.meters, metric: metric), ActivityUnits.distance(previous.meters, metric: metric))
                comparison("Confirmed sets", "\(total.sets)", "\(previous.sets)")
                if let effort = total.effort { LabeledContent("Current rated effort", value: "\(ActivityUnits.number(effort)) / 10") }
                Text("The current period includes all logs so far. Previous values cover the entire preceding period.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Your goals") {
                ForEach(store.data.training.profile.goals.keys.sorted { $0.rawValue < $1.rawValue }, id: \.self) { goal in
                    let count = goalDays(goal, sessions: workouts, interval: interval)
                    LabeledContent(goal.rawValue, value: "\(count) logged days")
                }
            }
            Section("Endurance pace") {
                Picker("Activity", selection: $endurance) {
                    ForEach([ActivityKind.run, .walk, .cycle], id: \.self) { Text($0.rawValue).tag($0) }
                }
                let logs = store.data.activity.records.filter { $0.kind == endurance && ($0.meters ?? 0) > 0 && $0.start >= interval.start && $0.start < interval.end }.sorted { $0.start < $1.start }
                if !logs.isEmpty {
                    Chart(logs) { log in
                        PointMark(x: .value("Session", log.start), y: .value(metric ? "Minutes/km" : "Minutes/mile", (log.duration / 60) / ((log.meters ?? 1) / (metric ? 1000 : 1609.344)))).foregroundStyle(.teal)
                    }.frame(height: 135)
                    ForEach(Array(logs.suffix(5).reversed())) { log in NavigationLink { ActivityRecordDetail(record: log) } label: {
                        LabeledContent(log.start.formatted(date: .abbreviated, time: .omitted), value: ActivityUnits.pace(log.duration, meters: log.meters ?? 0, metric: metric))
                    } }
                } else { Text("Log \(endurance.rawValue.lowercased()) with distance and duration to see pace.").font(.callout).foregroundStyle(.secondary) }
            }
            if !exercises.isEmpty {
                Section("Exercise performance") { ForEach(exercises) { ex in NavigationLink(ex.name) { ActivityExerciseDetail(exercise: ex) } } }
            }
            if !marks.isEmpty {
                Section("Personal records") { ForEach(marks.reversed()) { mark in VStack(alignment: .leading) { Text(mark.name); Text("\(ActivityUnits.performance(mark.value, unit: mark.unit, metric: metric)) · \(mark.date.formatted(.dateTime.month(.abbreviated).day()))").font(.caption).foregroundStyle(.secondary) } } }
            }
        }.darkListStyle().navigationTitle("Progress reports")
    }
    private func comparison(_ title: String, _ now: String, _ before: String) -> some View {
        LabeledContent { VStack(alignment: .trailing) { Text(now); Text("\(before) previously").font(.caption).foregroundStyle(.secondary) } } label: { Text(title) }
    }
    private func goalDays(_ goal: TrainingGoal, sessions: [TrainingSession], interval: DateInterval) -> Int {
        var days = Set<Date>()
        let calendar = Calendar.current
        for session in sessions {
            let matches = session.sets.contains { set in
                guard let ex = store.data.training.exercise(id: set.exerciseID) else { return false }
                switch goal {
                case .strength, .muscle: return ex.movement.isStrength
                case .running: return ex.movement == .run
                case .walking: return ex.movement == .walk
                case .cycling: return ex.movement == .cycle
                case .endurance: return ex.movement.isEndurance
                case .mobility: return ex.movement == .mobility
                case .bodyweight: return ex.equipment.isEmpty && ex.movement.isStrength
                case .general: return true
                }
            }
            if matches { days.insert(calendar.startOfDay(for: session.startedAt)) }
        }
        for record in store.data.activity.records where record.start >= interval.start && record.start < interval.end {
            let matches = goal == .general || (goal == .endurance && [.run,.walk,.cycle,.sport].contains(record.kind))
                || (goal == .running && record.kind == .run) || (goal == .walking && record.kind == .walk)
                || (goal == .cycling && record.kind == .cycle) || (goal == .mobility && record.kind == .mobility)
            if matches { days.insert(calendar.startOfDay(for: record.start)) }
        }
        return days.count
    }
}

struct ActivityExerciseDetail: View {
    @EnvironmentObject var store: AppStore
    let exercise: TrainingExercise
    var body: some View {
        let index = ActivityIndex(training: store.data.training, activity: store.data.activity)
        let points = index.performance[exercise.id] ?? []
        let sourceUnit = ActivityIndex.performanceUnit(exercise)
        let metric = store.data.preferences.metric
        let unit = ActivityUnits.performanceUnit(sourceUnit, metric: metric)
        List {
            Section("Technique") {
                Text(exercise.instructions)
                LabeledContent("Tracking", value: exercise.tracking.rawValue)
                Text(exercise.mistake).font(.callout).foregroundStyle(.secondary)
            }
            Section("Best confirmed set per session") {
                if !points.isEmpty {
                    Chart(points) { p in
                        LineMark(x: .value("Date", p.date), y: .value(unit, ActivityUnits.performanceValue(p.value, unit: sourceUnit, metric: metric))).foregroundStyle(.teal)
                        PointMark(x: .value("Date", p.date), y: .value(unit, ActivityUnits.performanceValue(p.value, unit: sourceUnit, metric: metric))).foregroundStyle(p.isRecord ? .orange : .teal)
                    }.frame(height: 160)
                    ForEach(points.reversed()) { p in
                        NavigationLink { ActivityDayDetail(date: p.date) } label: {
                            LabeledContent(p.date.formatted(date: .abbreviated, time: .omitted), value: ActivityUnits.performance(p.value, unit: sourceUnit, metric: metric))
                        }
                    }
                } else { Text("No comparable sets logged.").foregroundStyle(.secondary) }
                if exercise.tracking == .loadReps { Text("Estimated one-rep maximum uses confirmed sets of 1–10 repetitions. The first session sets the baseline.").font(.caption).foregroundStyle(.secondary) }
            }
        }.darkListStyle().navigationTitle(exercise.name)
    }
}

struct ActivityMilestones: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        let training = store.data.training
        let activity = store.data.activity
        let index = ActivityIndex(training: training, activity: activity)
        let streak = index.streak(asOf: .now, recoveryDays: activity.recoveryDays)
        let strength = training.history.filter { session in session.sets.contains { training.exercise(id: $0.exerciseID)?.movement.isStrength == true } }
        let modes = Set(strength.flatMap(\.sets).compactMap { training.exercise(id: $0.exerciseID)?.movement }.filter(\.isStrength))
        let cardio = activity.records.filter { [.run,.walk,.cycle].contains($0.kind) }
        let timed = training.history.flatMap(\.sets).filter { training.exercise(id: $0.exerciseID)?.movement.isEndurance == true }
        let distance = cardio.compactMap(\.meters).reduce(0,+) + timed.map(\.meters).reduce(0,+)
        List {
            Section("Overall logging level") {
                let level = Int(sqrt(Double(streak.activeDays)))
                LabeledContent("Level", value: "\(level)")
                milestone("Next level", streak.activeDays, (level + 1) * (level + 1), unit: "active days")
            }
            Section("Strength path") {
                milestone("First strength session", strength.count, 1, unit: "sessions")
                milestone("Movement variety", modes.count, 4, unit: "patterns")
                milestone("Practice", strength.count, 12, unit: "sessions")
                milestone("Repeat performance", index.records.filter { training.exercise(id: $0.exerciseID)?.movement.isStrength == true }.count, 5, unit: "records")
            }
            Section("Endurance path") {
                milestone("First outing", cardio.count + timed.count, 1, unit: "activity or timed set")
                milestone("Distance base", Int(distance / 1000), 10, unit: "km")
                milestone("Distance milestone", Int(distance / 1000), 50, unit: "km")
            }
            Text("Levels reflect logged training and active days. Recovery days preserve your consistency.").font(.footnote).foregroundStyle(.secondary)
        }.darkListStyle().navigationTitle("Levels & milestones")
    }
    private func milestone(_ title: String, _ value: Int, _ target: Int, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: value >= target ? "checkmark.seal.fill" : "circle.dashed").font(.headline)
            ProgressView(value: Double(min(value, target)), total: Double(target)).tint(Theme.mint)
            Text("\(min(value, target)) of \(target) \(unit)").font(.caption).foregroundStyle(.secondary)
        }.padding(.vertical, 4)
    }
}

struct ActivityWrappedView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let date: Date
    @State private var page = 0
    var body: some View {
        let index = ActivityIndex(training: store.data.training, activity: store.data.activity)
        let range = ActivityPeriod.year.interval(date)
        let summary = index.summary(in: range)
        let active = index.totals.keys.filter { $0 >= range.start && $0 < range.end }.count
        let records = index.records.filter { $0.date >= range.start && $0.date < range.end }.count
        let slides = [("calendar", "\(active)", "active days"), ("clock", ActivityUnits.time(summary.seconds), "of logged movement"),
                      ("figure.strengthtraining.traditional", "\(summary.sets)", "completed sets"), ("rosette", "\(records)", "new exercise records")]
        ZStack {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 220, opacity: 0.45)
                .frame(maxHeight: .infinity, alignment: .top)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Text(date.formatted(.dateTime.year()))
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                TabView(selection: $page) {
                    ForEach(slides.indices, id: \.self) { i in
                        VStack(spacing: 18) {
                            Image(systemName: slides[i].0)
                                .font(.system(size: 56, weight: .light))
                                .foregroundStyle(Theme.mint)
                                .accessibilityHidden(true)
                            Text(slides[i].1)
                                .font(.system(size: 48, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .contentTransition(.numericText())
                            Text(slides[i].2)
                                .font(.title3)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .padding(28)
                        .frame(maxWidth: .infinity)
                        .glassCard(cornerRadius: 28, highlighted: true)
                        .padding(.horizontal, 18)
                        .tag(i)
                        .accessibilityElement(children: .combine)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                Text("\(page + 1) of \(slides.count)")
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                Button {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.85)) {
                        page = (page + 1) % slides.count
                    }
                } label: {
                    Text(page == slides.count - 1 ? "Replay" : "Next highlight")
                        .font(.headline)
                        .foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
            }
            .padding(.vertical)
        }
        .navigationTitle("Fitness Wrapped")
        .navigationBarTitleDisplayMode(.inline)
    }
}
