import SwiftUI
import Combine
import FitnessCore
#if canImport(UIKit)
import UIKit
#endif

/// Dedicated HIIT, Tabata, EMOM & Custom Interval Timer Studio with audio cues, haptics,
/// and 1-tap conditioning session logging to Activity history.
struct IntervalTimerView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    enum Preset: String, CaseIterable, Identifiable {
        case tabata = "Tabata"
        case hiit = "HIIT 40/20"
        case emom = "EMOM"
        case custom = "Custom"
        var id: String { rawValue }
    }

    enum Phase: Equatable {
        case idle
        case prepare(left: Int)
        case work(round: Int, left: Int)
        case rest(round: Int, left: Int)
        case finished
    }

    @State private var preset: Preset = .tabata
    @State private var workSeconds: Int = 20
    @State private var restSeconds: Int = 10
    @State private var rounds: Int = 8

    @State private var phase: Phase = .idle
    @State private var isPaused = false
    @State private var totalElapsed: Int = 0
    @State private var loggedToHistory = false

    private let ticker = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()

            VStack(spacing: 20) {
                if phase == .idle {
                    setupView
                } else if phase == .finished {
                    finishedView
                } else {
                    activeTimerView
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .navigationTitle("Interval Timer")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(ticker) { _ in
            guard !isPaused else { return }
            tickSecond()
        }
        .onChange(of: phase) { _, newPhase in
            #if canImport(UIKit)
            let active = newPhase != .idle && newPhase != .finished && !isPaused
            UIApplication.shared.isIdleTimerDisabled = active
            #endif
        }
        .onChange(of: isPaused) { _, paused in
            #if canImport(UIKit)
            let active = phase != .idle && phase != .finished && !paused
            UIApplication.shared.isIdleTimerDisabled = active
            #endif
        }
        .onDisappear {
            #if canImport(UIKit)
            UIApplication.shared.isIdleTimerDisabled = false
            #endif
        }
    }

    // MARK: - Setup View

    private var setupView: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                SegmentedGlassControl(selection: $preset) { $0.rawValue }
                    .onChange(of: preset) { _, p in
                        applyPreset(p)
                    }

                VStack(spacing: 12) {
                    stepperCard(title: "WORK", valueText: "\(workSeconds)s", accent: Theme.mint, onMinus: {
                        workSeconds = max(5, workSeconds - 5)
                        preset = .custom
                    }, onPlus: {
                        workSeconds = min(300, workSeconds + 5)
                        preset = .custom
                    })

                    stepperCard(title: "REST", valueText: restSeconds == 0 ? "None" : "\(restSeconds)s", accent: Color.orange, onMinus: {
                        restSeconds = max(0, restSeconds - 5)
                        preset = .custom
                    }, onPlus: {
                        restSeconds = min(180, restSeconds + 5)
                        preset = .custom
                    })

                    stepperCard(title: "ROUNDS", valueText: "\(rounds)", accent: Theme.textPrimary, onMinus: {
                        rounds = max(1, rounds - 1)
                        preset = .custom
                    }, onPlus: {
                        rounds = min(30, rounds + 1)
                        preset = .custom
                    })
                }

                let totalSec = (workSeconds + restSeconds) * rounds - restSeconds
                HStack {
                    Label("Total duration", systemImage: "clock")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text(formatClock(max(workSeconds, totalSec)))
                        .font(.headline.weight(.bold).monospacedDigit())
                        .foregroundStyle(Theme.mint)
                }
                .padding(14)
                .glassCard(cornerRadius: 16)

                Button {
                    startTimer()
                } label: {
                    Label("Start \(preset.rawValue)", systemImage: "play.fill")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
            .padding(.bottom, 24)
        }
    }

    private func stepperCard(title: String, valueText: String, accent: Color, onMinus: @escaping () -> Void, onPlus: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
                .font(.caption.weight(.bold))
                .tracking(1.0)
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            HStack(spacing: 14) {
                Button(action: onMinus) {
                    Image(systemName: "minus")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)

                Text(valueText)
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(accent)
                    .frame(minWidth: 62)

                Button(action: onPlus) {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.mint)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Theme.mintTint))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .glassCard(cornerRadius: 18)
    }

    // MARK: - Active Timer View

    private var activeTimerView: some View {
        let info = activePhaseInfo
        return VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 6) {
                Text(info.subtitle)
                    .font(.caption.weight(.bold))
                    .tracking(1.4)
                    .foregroundStyle(info.color)
                Text(info.title)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
            }

            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.08), lineWidth: 10)
                    .frame(width: 240, height: 240)
                Circle()
                    .trim(from: 0, to: info.progress)
                    .stroke(info.color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 240, height: 240)
                    .animation(.linear(duration: 0.9), value: info.progress)
                VStack(spacing: 4) {
                    Text(formatClock(info.secondsLeft))
                        .font(.system(size: 64, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isPaused ? Color.orange : Theme.textPrimary)
                        .contentTransition(.numericText())
                    Text("Elapsed \(formatClock(totalElapsed))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            Spacer()

            HStack(spacing: 12) {
                Button {
                    isPaused.toggle()
                    fireLightHaptic()
                } label: {
                    Label(isPaused ? "Resume" : "Pause", systemImage: isPaused ? "play.fill" : "pause.fill")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)

                Button {
                    if totalElapsed >= 15 {
                        phase = .finished
                    } else {
                        phase = .idle
                    }
                } label: {
                    Text("End")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 15)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 16)
        }
    }

    // MARK: - Finished View

    private var finishedView: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "flame.fill")
                .font(.system(size: 56))
                .foregroundStyle(Theme.mint)
            Text("Conditioning Complete")
                .font(.title.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
            Text("\(preset.rawValue) · \(rounds) rounds · \(formatClock(totalElapsed)) total")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)

            Button {
                logConditioning()
            } label: {
                Label(loggedToHistory ? "Logged to Activity" : "Log to Activity Streak", systemImage: loggedToHistory ? "checkmark.circle.fill" : "plus.circle.fill")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(loggedToHistory ? Theme.mint : Color.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Capsule().fill(loggedToHistory ? Theme.mintTint : Theme.mint))
            }
            .buttonStyle(.plain)
            .disabled(loggedToHistory)

            Button {
                loggedToHistory = false
                totalElapsed = 0
                phase = .idle
            } label: {
                Text("New Timer")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .buttonStyle(.plain)
            Spacer()
        }
    }

    // MARK: - Engine

    private var activePhaseInfo: (title: String, subtitle: String, secondsLeft: Int, progress: Double, color: Color) {
        switch phase {
        case .prepare(let left):
            return ("GET READY", "STARTING SOON", left, Double(5 - left) / 5.0, Theme.mint)
        case .work(let round, let left):
            let p = workSeconds > 0 ? Double(workSeconds - left) / Double(workSeconds) : 1
            return ("WORK", "ROUND \(round) OF \(rounds)", left, p, Theme.mint)
        case .rest(let round, let left):
            let p = restSeconds > 0 ? Double(restSeconds - left) / Double(restSeconds) : 1
            return ("REST", "ROUND \(round) OF \(rounds)", left, p, Color.orange)
        default:
            return ("", "", 0, 0, Theme.mint)
        }
    }

    private func applyPreset(_ p: Preset) {
        switch p {
        case .tabata:
            workSeconds = 20; restSeconds = 10; rounds = 8
        case .hiit:
            workSeconds = 40; restSeconds = 20; rounds = 10
        case .emom:
            workSeconds = 60; restSeconds = 0; rounds = 10
        case .custom:
            break
        }
    }

    private func startTimer() {
        totalElapsed = 0
        loggedToHistory = false
        isPaused = false
        phase = .prepare(left: 5)
        AppSoundEngine.shared.play(.workoutStart, prefs: store.data.preferences.audioCoach)
        fireMediumHaptic()
    }

    private func tickSecond() {
        switch phase {
        case .prepare(let left):
            if left > 1 {
                phase = .prepare(left: left - 1)
                if left - 1 <= 3 {
                    AppSoundEngine.shared.play(.countdownTick, prefs: store.data.preferences.audioCoach)
                }
            } else {
                phase = .work(round: 1, left: workSeconds)
                AppSoundEngine.shared.play(.exerciseStart, prefs: store.data.preferences.audioCoach)
                fireMediumHaptic()
            }
        case .work(let round, let left):
            totalElapsed += 1
            if left > 1 {
                phase = .work(round: round, left: left - 1)
                if left - 1 <= 3 {
                    AppSoundEngine.shared.play(.countdownTick, prefs: store.data.preferences.audioCoach)
                }
            } else if round >= rounds {
                phase = .finished
                AppSoundEngine.shared.play(.workoutComplete, prefs: store.data.preferences.audioCoach)
                fireSuccessHaptic()
            } else if restSeconds > 0 {
                phase = .rest(round: round, left: restSeconds)
                AppSoundEngine.shared.play(.recoveryStart, prefs: store.data.preferences.audioCoach)
                fireLightHaptic()
            } else {
                phase = .work(round: round + 1, left: workSeconds)
                AppSoundEngine.shared.play(.exerciseStart, prefs: store.data.preferences.audioCoach)
                fireMediumHaptic()
            }
        case .rest(let round, let left):
            totalElapsed += 1
            if left > 1 {
                phase = .rest(round: round, left: left - 1)
                if left - 1 <= 3 {
                    AppSoundEngine.shared.play(.countdownTick, prefs: store.data.preferences.audioCoach)
                }
            } else {
                phase = .work(round: round + 1, left: workSeconds)
                AppSoundEngine.shared.play(.recoveryEnd, prefs: store.data.preferences.audioCoach)
                fireMediumHaptic()
            }
        default:
            break
        }
    }

    private func logConditioning() {
        let dur = max(30, Double(totalElapsed))
        let start = Date().addingTimeInterval(-dur)
        let record = ActivityRecord(
            kind: .sport,
            name: "\(preset.rawValue) Intervals (\(rounds) rds)",
            start: start,
            duration: dur,
            effort: 8,
            source: .manual
        )
        store.update { _ = $0.activity.insert(record) }
        loggedToHistory = true
        fireSuccessHaptic()
    }

    private func formatClock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func fireLightHaptic() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    private func fireMediumHaptic() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }

    private func fireSuccessHaptic() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}
