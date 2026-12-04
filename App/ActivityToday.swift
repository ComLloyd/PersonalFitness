import SwiftUI
import FitnessCore

struct TodayView: View {
    @EnvironmentObject var store: AppStore
    private let calendar = Calendar.current
    var body: some View {
        let now = Date()
        let training = store.data.training
        let activity = store.data.activity
        let index = ActivityIndex(training: training, activity: activity)
        let readiness = activity.readiness(on: now, index: index)
        let health = activity.health(on: now)
        let today = calendar.startOfDay(for: now)
        let next = training.plan.filter { !$0.items.isEmpty && $0.date > today && !calendar.isDate($0.date, inSameDayAs: now) }.sorted { $0.date < $1.date }
        let day = training.plan.first { calendar.isDate($0.date, inSameDayAs: now) && !$0.items.isEmpty }
        let finished = training.history.filter { calendar.isDate($0.startedAt, inSameDayAs: now) }
        let week = ActivityPeriod.week.interval(now)
        let nutrition = store.data.nutrition.summary(on: now)
        List {
            if training.active != nil {
                Section {
                    Button { NotificationCenter.default.post(name: .openTrainingTab, object: nil) } label: {
                        Label("Resume your workout", systemImage: "play.circle.fill").font(.headline)
                    }
                }
            }
            Section(now.formatted(.dateTime.weekday(.wide).month(.wide).day())) {
                if let score = readiness.score {
                    HStack(spacing: 16) {
                        ZStack {
                            Circle().stroke(Color.secondary.opacity(0.15), lineWidth: 6)
                            Circle().trim(from: 0, to: Double(score) / 100).stroke(.teal, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                            Text("\(score)").font(.title3.bold()).monospacedDigit()
                        }.frame(width: 60, height: 60).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Estimated readiness").font(.headline)
                            Text(score < 55 ? "Make room for recovery" : score < 75 ? "Check in before training" : "Ready for your planned session").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 5).accessibilityElement(children: .combine).accessibilityValue("\(score) of 100")
                    ForEach(readiness.reasons, id: \.self) { Text($0).font(.callout) }
                    NavigationLink("Update check-in") { ActivityCheckIn(date: now) }
                } else {
                    NavigationLink { ActivityCheckIn(date: now) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("How is your energy today?").font(.headline)
                            Text("A quick check-in gives your plan a starting point for today’s readiness estimate.").font(.subheadline).foregroundStyle(.secondary)
                        }.padding(.vertical, 4)
                    }
                }
            }
            Section("Today’s training") {
                if !finished.isEmpty {
                    ForEach(finished) { session in NavigationLink { ActivitySessionDetail(session: session) } label: {
                        Label(session.title, systemImage: "checkmark.circle.fill").foregroundStyle(.teal)
                    } }
                }
                if let day, !finished.contains(where: { $0.planDate.map { calendar.isDate($0, inSameDayAs: now) } ?? false }) {
                    NavigationLink { TrainingPlanView(day: day) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(day.title).font(.headline)
                            Text("\(day.minutes) min · \(day.items.count) exercises").font(.subheadline).foregroundStyle(.secondary)
                            if !day.reason.isEmpty { Text(day.reason).font(.footnote).foregroundStyle(.secondary) }
                        }.padding(.vertical, 3)
                    }
                } else if finished.isEmpty {
                    Label("Recovery day", systemImage: "leaf")
                    Text("Your next planned session will appear below. Choose comfortable movement if it fits your day.").font(.callout).foregroundStyle(.secondary)
                }
            }
            CoachInsightView()
            Section("This week") {
                let scheduled = activity.scheduledDays.filter { $0 >= week.start && $0 < week.end }
                let completed = Set(training.history.compactMap(\.planDate).map { calendar.startOfDay(for: $0) })
                let done = scheduled.filter { completed.contains($0) }.count
                if !scheduled.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent("Scheduled workouts", value: "\(done) of \(scheduled.count) complete")
                        ProgressView(value: Double(done), total: Double(scheduled.count)).tint(.teal)
                    }.padding(.vertical, 2)
                }
                let streak = index.streak(asOf: now, recoveryDays: activity.recoveryDays)
                if streak.current > 0 { LabeledContent("Consistency streak", value: "\(streak.current) active days") }
                let total = index.summary(in: week)
                if total.active { LabeledContent("Active time", value: ActivityUnits.time(total.seconds)) }
                NavigationLink("View progress reports") { ActivityReports() }
            }
            let recovering = BodyAnalytics.analyze(training, asOf: now)
                .compactMap { key, est -> (String, Int)? in
                    guard let pct = est.recoveryPercent, pct < 80 else { return nil }
                    return (key, pct)
                }
                .sorted { $0.1 < $1.1 }
            if !recovering.isEmpty {
                Section {
                    ForEach(Array(recovering.prefix(3)), id: \.0) { key, pct in
                        NavigationLink { MuscleDetail(key: key) } label: {
                            LabeledContent(ActivityAnatomy.names[key] ?? key, value: "\(pct)% est. recovery")
                        }
                    }
                } header: { Text("Recovery insights") } footer: {
                    Text("Estimated from recent confirmed sets. Use soreness and energy alongside these values.")
                }
            }
            if health.hasValues || index.day(now).activities > 0 {
                Section("Activity & recovery") {
                    if let sleep = health.sleepHours { LabeledContent("Sleep", value: "\(ActivityUnits.number(sleep)) hr") }
                    if let steps = health.steps { LabeledContent("Steps", value: steps.formatted()) }
                    if index.day(now).activities > 0 { LabeledContent("Activities", value: "\(index.day(now).activities)") }
                    NavigationLink("View day log") { ActivityDayDetail(date: now) }
                }
            }
            if nutrition.foodCount > 0 || nutrition.waterML > 0 {
                Section("Nutrition logged") {
                    if nutrition.foodCount > 0 {
                        LabeledContent("Food items", value: "\(nutrition.foodCount)")
                        if let protein = nutrition.nutrients.proteinGrams { LabeledContent("Protein logged", value: "\(ActivityUnits.number(protein)) g") }
                    }
                    if nutrition.waterML > 0 { LabeledContent("Water logged", value: store.data.preferences.metric ? "\(ActivityUnits.number(nutrition.waterML)) mL" : "\(ActivityUnits.number(nutrition.waterML / 29.5735)) fl oz") }
                }
            }
            if !next.isEmpty {
                Section("Upcoming sessions") {
                    ForEach(Array(next.prefix(2))) { plan in NavigationLink { TrainingPlanView(day: plan) } label: {
                        VStack(alignment: .leading) { Text(plan.title); Text("\(plan.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())) · \(plan.minutes) min").font(.caption).foregroundStyle(.secondary) }
                    } }
                }
            }
            let recent = index.records.filter { now.timeIntervalSince($0.date) <= 7 * 86400 }.suffix(3)
            if !recent.isEmpty {
                Section("Recent records") { ForEach(recent.reversed()) { mark in
                    NavigationLink { ActivityDayDetail(date: mark.date) } label: {
                        VStack(alignment: .leading) { Text(mark.name); Text(ActivityUnits.performance(mark.value, unit: mark.unit, metric: store.data.preferences.metric)).font(.caption).foregroundStyle(.secondary) }
                    }
                } }
            }
        }.navigationTitle("Today")
    }
}
