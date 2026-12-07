import SwiftUI
import FitnessCore

/// WHOOP / Apple Fitness-style Weekly Performance Report & Monthly Challenges screen.
struct WeeklyReportView: View {
    @EnvironmentObject var store: AppStore

    private var metric: Bool { store.data.preferences.metric }
    private var weightUnit: String { metric ? "kg" : "lb" }

    var body: some View {
        let now = Date()
        let report = WeeklyPerformanceReport.build(
            training: store.data.training,
            activity: store.data.activity,
            nutrition: store.data.nutrition,
            now: now
        )
        let challenges = MonthlyChallenge.evaluate(
            training: store.data.training,
            activity: store.data.activity,
            metric: metric,
            now: now
        )

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                // Coach Takeaway Banner
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("WEEKLY ASSESSMENT")
                            .font(.caption2.weight(.bold))
                            .tracking(0.9)
                            .foregroundStyle(Theme.mint)
                        Text(report.takeaway)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary.opacity(0.92))
                            .lineSpacing(3)
                    }
                }
                .padding(16)
                .glassCard(cornerRadius: 20, highlighted: true)

                // This Week vs Last Week Comparison Grid
                VStack(alignment: .leading, spacing: 12) {
                    Text("THIS WEEK VS. LAST WEEK")
                        .font(.caption2.weight(.bold))
                        .tracking(0.9)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.leading, 4)

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        compareCard(
                            title: "Workouts",
                            value: "\(report.thisWeekWorkouts)",
                            sub: "Last wk: \(report.lastWeekWorkouts)",
                            deltaPositive: report.thisWeekWorkouts >= report.lastWeekWorkouts
                        )
                        compareCard(
                            title: "Working Sets",
                            value: "\(report.thisWeekSets)",
                            sub: "Last wk: \(report.lastWeekSets)",
                            deltaPositive: report.thisWeekSets >= report.lastWeekSets
                        )
                        compareCard(
                            title: "Active Time",
                            value: "\(report.thisWeekMinutes) min",
                            sub: "Last wk: \(report.lastWeekMinutes) min",
                            deltaPositive: report.thisWeekMinutes >= report.lastWeekMinutes
                        )
                        let volShown = metric ? report.thisWeekVolumeKg : (report.thisWeekVolumeKg / 0.45359237)
                        let deltaText = report.volumeDeltaPercent.map { "\($0 >= 0 ? "+" : "")\($0)% vs last wk" } ?? "Fuel days: \(report.nutritionLoggedDays)/7"
                        compareCard(
                            title: "Volume",
                            value: volShown > 0 ? "\(Int(volShown.rounded()).formatted()) \(weightUnit)" : "—",
                            sub: deltaText,
                            deltaPositive: (report.volumeDeltaPercent ?? 0) >= 0
                        )
                    }
                }

                // Monthly Challenges (Apple Fitness Style)
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("MONTHLY CHALLENGES")
                            .font(.caption2.weight(.bold))
                            .tracking(0.9)
                            .foregroundStyle(Theme.mint)
                        Spacer()
                        if let first = challenges.first {
                            Text("\(first.daysRemaining)d left")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .padding(.horizontal, 4)

                    ForEach(challenges) { ch in
                        HStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .stroke(Color.white.opacity(0.09), lineWidth: 5)
                                    .frame(width: 52, height: 52)
                                Circle()
                                    .trim(from: 0, to: ch.progress)
                                    .stroke(Theme.mint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                    .frame(width: 52, height: 52)
                                Image(systemName: ch.symbol)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(ch.isCompleted ? Theme.mint : Theme.textPrimary)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(ch.title)
                                        .font(.headline.weight(.bold))
                                        .foregroundStyle(Theme.textPrimary)
                                    if ch.isCompleted {
                                        Image(systemName: "checkmark.seal.fill")
                                            .font(.caption)
                                            .foregroundStyle(Theme.mint)
                                    }
                                }
                                Text(ch.detail)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                Text("\(ch.currentLabel) / \(ch.targetLabel)")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(Theme.mint)
                            }
                            Spacer()
                        }
                        .padding(15)
                        .glassCard(cornerRadius: 18, highlighted: ch.isCompleted)
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, Theme.tabBarClearance)
        }
        .darkScreenBackground()
        .navigationTitle("Weekly Report")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func compareCard(title: String, value: String, sub: String, deltaPositive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title.uppercased())
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(sub)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(deltaPositive ? Theme.mint : Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassCard(cornerRadius: 16)
    }
}
