import SwiftUI
import FitnessCore

/// WithU-style Structured Multi-Week Programs Browser & 1-Tap Enrollment Hub.
struct ProgramsHubView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    enum Filter: String, CaseIterable, Identifiable {
        case all = "All"
        case fatLoss = "Fat Loss"
        case strength = "Strength"
        case muscle = "Muscle"
        case home = "Home / BW"
        case endurance = "Cardio & Mobility"
        var id: String { rawValue }
    }

    @State private var filter: Filter = .all
    @State private var selectedProgram: TrainingProgramTemplate? = nil
    @State private var enrolledToast: String? = nil

    var body: some View {
        let filtered = ProgramsCatalog.programs.filter { p in
            switch filter {
            case .all: return true
            case .fatLoss: return p.goal == .fatLoss
            case .strength: return p.goal == .strength
            case .muscle: return p.goal == .muscle
            case .home: return p.recommendedLocationID == "bodyweight" || p.recommendedLocationID == "limited"
            case .endurance: return [.running, .endurance, .mobility].contains(p.goal)
            }
        }

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                if let toast = enrolledToast {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Theme.mint)
                        Text(toast)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                    }
                    .padding(12)
                    .glassCard(cornerRadius: 14, highlighted: true)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Filter.allCases) { item in
                            let active = filter == item
                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) { filter = item }
                            } label: {
                                Text(item.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(active ? Color.black : Theme.textSecondary)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background(
                                        Capsule()
                                            .fill(active ? Theme.mint : Color.white.opacity(0.06))
                                            .overlay(Capsule().strokeBorder(active ? Color.clear : Theme.borderSubtle, lineWidth: 1))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                ForEach(filtered) { program in
                    programCard(program)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, Theme.tabBarClearance)
        }
        .darkScreenBackground()
        .navigationTitle("Training Programs")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedProgram) { program in
            ProgramDetailSheet(program: program) {
                store.update { data in
                    data.training.enroll(in: program)
                }
                selectedProgram = nil
                enrolledToast = "Enrolled in \(program.title) · Weekly calendar updated!"
            }
            .preferredColorScheme(.dark)
            .tint(Theme.mint)
        }
    }

    private func programCard(_ program: TrainingProgramTemplate) -> some View {
        Button {
            selectedProgram = program
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    WorkoutIconTile(symbol: program.symbol, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(program.weeks) WEEKS · \(program.daysPerWeek) DAYS/WK · \(program.minutesPerSession) MIN")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.mint)
                        Text(program.title)
                            .font(.headline.weight(.bold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(program.subtitle)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.top, 4)
                }

                HStack(spacing: 8) {
                    pill(program.split.rawValue)
                    pill(program.difficulty.rawValue)
                    Spacer()
                }
            }
            .padding(16)
            .glassCard(cornerRadius: 20)
        }
        .buttonStyle(.plain)
    }

    private func pill(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.white.opacity(0.06)))
    }
}

private struct ProgramDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let program: TrainingProgramTemplate
    let onEnroll: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        WorkoutIconTile(symbol: program.symbol, size: 54)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(program.weeks)-WEEK PROGRAM")
                                .font(.caption2.weight(.bold))
                                .tracking(1.0)
                                .foregroundStyle(Theme.mint)
                            Text(program.title)
                                .font(.title2.weight(.bold))
                                .foregroundStyle(Theme.textPrimary)
                        }
                    }

                    Text(program.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .lineSpacing(3)

                    HStack(spacing: 10) {
                        statBox("Duration", "\(program.weeks) wks")
                        statBox("Schedule", "\(program.daysPerWeek)d / wk")
                        statBox("Session", "\(program.minutesPerSession) min")
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("WHAT YOU GET")
                            .font(.caption2.weight(.bold))
                            .tracking(0.9)
                            .foregroundStyle(Theme.mint)
                        ForEach(program.highlights, id: \.self) { item in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(Theme.mint)
                                    .padding(.top, 2)
                                Text(item)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.textPrimary)
                            }
                        }
                    }
                    .padding(16)
                    .glassCard(cornerRadius: 18)

                    Button(action: onEnroll) {
                        Label("Enroll & Build My Schedule", systemImage: "sparkles")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(Color.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Capsule().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)
                }
                .padding(20)
            }
            .darkScreenBackground()
            .navigationTitle("Program Overview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
    }

    private func statBox(_ title: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.headline.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassCard(cornerRadius: 14)
    }
}
