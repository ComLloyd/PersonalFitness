import Foundation
import AVFoundation
import CoreMotion
import SwiftUI
import UIKit
import FitnessCore

/// Offline audio coach using native iOS AVSpeechSynthesizer and lightweight synthesized tone chimes.
/// Ducks background music during announcements, supports Bluetooth headphones, and stops cleanly on pause/interruption.
@MainActor
final class WorkoutAudioCoach: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var audioFormat: AVAudioFormat?
    private var interruptionObserver: NSObjectProtocol?
    private var routeObserver: NSObjectProtocol?
    private var preferences = AudioCoachPreferences()
    private var isSpeaking = false

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let notifyHaptic = UINotificationFeedbackGenerator()

    override init() {
        super.init()
        synthesizer.delegate = self
        setupNotifications()
    }

    deinit {
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        if let routeObserver { NotificationCenter.default.removeObserver(routeObserver) }
    }

    func configure(_ prefs: AudioCoachPreferences) {
        preferences = prefs
        if !prefs.enabled {
            stopAll()
        }
    }

    func handle(cues: [GuidedCue], paused: Bool) {
        guard !paused else { return }
        for cue in cues {
            deliver(cue)
        }
    }

    private var phraseIndex = 0

    func testSample() {
        AppSoundEngine.shared.play(.exerciseStart, prefs: preferences)
        switch preferences.persona {
        case .chimesOnly:
            break
        case .technical:
            speak("Set up for Push-up. Brace your trunk, control the lowering phase, and drive smoothly. Three, two, one.", urgent: true)
        case .highEnergy:
            speak("Let's go! Next up, Push-up — own every single rep. Three, two, one, drive!", urgent: true)
        }
    }

    func stopAll() {
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        AppSoundEngine.shared.stop()
        playerNode?.stop()
        isSpeaking = false
        deactivateAudioSession()
    }

    private func pick(_ variants: [String]) -> String {
        guard !variants.isEmpty else { return "" }
        let line = variants[phraseIndex % variants.count]
        phraseIndex += 1
        return line
    }

    private func deliver(_ cue: GuidedCue) {
        let speakAllowed = preferences.masterEnabled && preferences.enabled && preferences.persona != .chimesOnly
        switch cue {
        case .workoutIntro(let title, let count):
            AppSoundEngine.shared.play(.workoutStart, prefs: preferences)
            guard speakAllowed, preferences.frequency != .minimal else { return }
            let intro: String
            if preferences.persona == .technical {
                intro = "Starting \(title). \(count) \(count == 1 ? "movement" : "movements") programmed. Prioritize clean form and steady breathing."
            } else {
                intro = pick([
                    "Let's get to work! Today's session is \(title) — \(count) \(count == 1 ? "movement" : "movements") lined up. Let's crush it.",
                    "Alright, \(title) is live. \(count) \(count == 1 ? "exercise" : "exercises") ahead. Bring the energy!"
                ])
            }
            speak(intro, urgent: false)

        case .prepare(let name, let target, let reminder, let isNew):
            AppSoundEngine.shared.play(.confirm, prefs: preferences)
            guard speakAllowed else { return }
            var parts: [String] = []
            if isNew {
                parts.append(pick([
                    "Next up, we've got \(name), \(target).",
                    "Moving into \(name). Aim for \(target).",
                    "Up next is \(name), \(target)."
                ]))
            } else {
                parts.append(pick([
                    "Back to \(name), \(target).",
                    "Next set of \(name). \(target).",
                    "Round two on \(name), \(target)."
                ]))
            }
            if let reminder, !reminder.isEmpty, preferences.frequency == .detailed || (preferences.frequency == .standard && isNew) {
                parts.append(reminder)
            }
            if preferences.frequency != .minimal {
                parts.append(pick(["Get set.", "Find your position.", "Ready when you are."]))
            }
            speak(parts.joined(separator: " "), urgent: true)

        case .countdown(let number):
            AppSoundEngine.shared.play(.countdownTick, prefs: preferences)
            guard preferences.masterEnabled, preferences.enabled else { return }
            let word = number == 3 ? "Three" : (number == 2 ? "Two" : "One")
            speak(word, urgent: true)

        case .begin:
            AppSoundEngine.shared.play(.exerciseStart, prefs: preferences)
            guard preferences.masterEnabled, preferences.enabled else { return }
            speak(pick(["Let's go.", "Begin.", "Here we go."]), urgent: true)

        case .repCount:
            // Crisp rhythmic audio tick + haptic instead of robotic spoken "1... 2... 3..."
            AppSoundEngine.shared.play(.repPace, prefs: preferences)

        case .timeRemaining(let seconds):
            AppSoundEngine.shared.play(.countdownTick, prefs: preferences)
            guard preferences.masterEnabled, preferences.enabled, preferences.frequency != .minimal else { return }
            if seconds <= 5 {
                speak("\(seconds) seconds.", urgent: false)
            } else {
                speak("\(seconds) left.", urgent: false)
            }

        case .setComplete:
            AppSoundEngine.shared.play(.exerciseFinish, prefs: preferences)

        case .recovery(let seconds, let nextName):
            AppSoundEngine.shared.play(.recoveryStart, prefs: preferences)
            guard preferences.masterEnabled, preferences.enabled else { return }
            if let nextName {
                speak(pick([
                    "Nice work. Take \(seconds) seconds to recover. \(nextName) is up next.",
                    "Great set. Catch your breath for \(seconds) seconds before \(nextName).",
                    "Solid effort. Rest \(seconds) seconds, then we're into \(nextName)."
                ]), urgent: true)
            } else {
                speak(pick([
                    "Nice work. Take \(seconds) seconds to recover.",
                    "Great set. Breathe and rest for \(seconds) seconds."
                ]), urgent: true)
            }

        case .workoutComplete:
            AppSoundEngine.shared.play(.workoutComplete, prefs: preferences)
            guard preferences.masterEnabled, preferences.enabled else { return }
            speak(pick([
                "Workout complete. Strong work today.",
                "That's a wrap. Really solid session today.",
                "Session finished. Take a moment to breathe and hydrate."
            ]), urgent: true)
        }
    }

    private func speak(_ text: String, urgent: Bool) {
        guard preferences.masterEnabled, preferences.enabled, preferences.speechVolume > 0.02 else { return }
        if urgent && synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        activateAudioSession()
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = Float(max(0.40, min(0.58, preferences.speakingRate)))
        utterance.pitchMultiplier = 1.02
        utterance.volume = Float(max(0.0, min(1.0, preferences.speechVolume)))
        utterance.preUtteranceDelay = 0.02
        utterance.postUtteranceDelay = 0.04
        if let id = preferences.voiceIdentifier, let chosen = AVSpeechSynthesisVoice(identifier: id) {
            utterance.voice = chosen
        } else {
            utterance.voice = Self.bestDefaultVoice()
        }
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    private func playTone(frequency: Double, duration: Double) {
        guard preferences.sfxVolume > 0.02 else { return }
        let volume = Float(max(0.0, min(1.0, preferences.sfxVolume)) * 0.26)
        activateAudioSession()
        do {
            if engine == nil {
                let eng = AVAudioEngine()
                let node = AVAudioPlayerNode()
                let fmt = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
                eng.attach(node)
                eng.connect(node, to: eng.mainMixerNode, format: fmt)
                try eng.start()
                engine = eng
                playerNode = node
                audioFormat = fmt
            }
            guard let engine, let playerNode, let audioFormat else { return }
            if !engine.isRunning { try engine.start() }
            let frameCount = AVAudioFrameCount(44_100 * duration)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: audioFormat, frameCapacity: frameCount) else { return }
            buffer.frameLength = frameCount
            if let channel = buffer.floatChannelData?[0] {
                let total = Int(frameCount)
                for i in 0..<total {
                    let t = Double(i) / 44_100.0
                    let env = sin(.pi * Double(i) / Double(max(1, total - 1)))
                    channel[i] = Float(sin(2.0 * .pi * frequency * t) * env) * volume
                }
            }
            playerNode.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            if !playerNode.isPlaying { playerNode.play() }
        } catch {
            return
        }
    }

    private func activateAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            let options: AVAudioSession.CategoryOptions = preferences.musicDucking
                ? [.mixWithOthers, .duckOthers]
                : [.mixWithOthers]
            try session.setCategory(.playback, mode: .voicePrompt, options: options)
            try session.setActive(true, options: [])
        } catch {
            return
        }
    }

    private func deactivateAudioSession() {
        guard !isSpeaking else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func setupNotifications() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let typeRaw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if let typeRaw, AVAudioSession.InterruptionType(rawValue: typeRaw) == .began {
                Task { @MainActor in self?.stopAll() }
            }
        }
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let reasonRaw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            if let reasonRaw, AVAudioSession.RouteChangeReason(rawValue: reasonRaw) == .oldDeviceUnavailable {
                Task { @MainActor in self?.stopAll() }
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if !self.synthesizer.isSpeaking {
                self.isSpeaking = false
                self.deactivateAudioSession()
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if !self.synthesizer.isSpeaking {
                self.isSpeaking = false
                self.deactivateAudioSession()
            }
        }
    }

    static func availableVoices() -> [AVSpeechSynthesisVoice] {
        let langPrefix = Locale.current.language.languageCode?.identifier ?? "en"
        let matching = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(langPrefix) }
        let list = matching.isEmpty ? AVSpeechSynthesisVoice.speechVoices() : matching
        return list.sorted { a, b in
            if a.quality.rawValue != b.quality.rawValue {
                return a.quality.rawValue > b.quality.rawValue
            }
            return a.name < b.name
        }
    }

    static func bestDefaultVoice() -> AVSpeechSynthesisVoice? {
        let voices = availableVoices()
        if let premium = voices.first(where: { $0.quality == .premium }) { return premium }
        if let enhanced = voices.first(where: { $0.quality == .enhanced }) { return enhanced }
        let preferredNames = ["Ava", "Zoe", "Evan", "Samantha", "Daniel", "Karen"]
        for name in preferredNames {
            if let match = voices.first(where: { $0.name.localizedCaseInsensitiveContains(name) }) {
                return match
            }
        }
        return AVSpeechSynthesisVoice(language: Locale.current.identifier) ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    static var hasNeuralVoiceInstalled: Bool {
        availableVoices().contains { $0.quality == .premium || $0.quality == .enhanced }
    }

    static func qualityTag(_ voice: AVSpeechSynthesisVoice) -> String {
        switch voice.quality {
        case .premium: return "Premium"
        case .enhanced: return "Enhanced"
        default: return "Compact"
        }
    }
}

/// Optional on-device CoreMotion vertical-acceleration repetition counter.
/// Advisory only: never logs sets automatically without explicit user confirmation.
@MainActor
final class WorkoutMotionAssist: ObservableObject {
    @Published private(set) var detectedReps: Int = 0
    @Published private(set) var isActive: Bool = false

    nonisolated(unsafe) private let manager = CMMotionManager()
    private var detector = MotionRepDetector()
    private let haptic = UIImpactFeedbackGenerator(style: .soft)

    var isAvailable: Bool {
        manager.isDeviceMotionAvailable
    }

    func start() {
        guard manager.isDeviceMotionAvailable, !isActive else { return }
        detector.reset()
        detectedReps = 0
        isActive = true
        manager.deviceMotionUpdateInterval = 1.0 / 30.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            // Project linear userAcceleration onto gravity axis for orientation-independent vertical motion.
            let ua = motion.userAcceleration
            let g = motion.gravity
            let verticalG = ua.x * g.x + ua.y * g.y + ua.z * g.z
            let t = motion.timestamp
            Task { @MainActor [weak self] in
                guard let self, self.isActive else { return }
                if self.detector.process(verticalG: verticalG, timestamp: t) {
                    self.detectedReps = self.detector.detectedReps
                    self.haptic.impactOccurred()
                }
            }
        }
    }

    func resetCount() {
        detector.reset()
        detectedReps = 0
    }

    func stop() {
        if manager.isDeviceMotionActive {
            manager.stopDeviceMotionUpdates()
        }
        isActive = false
    }

    deinit {
        if manager.isDeviceMotionActive {
            manager.stopDeviceMotionUpdates()
        }
    }
}

struct AudioCoachSettingsView: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var tester = WorkoutAudioCoach()

    private var prefs: AudioCoachPreferences { store.data.preferences.audioCoach }

    private func updateAudio(_ edit: (inout AudioCoachPreferences) -> Void) {
        store.update { edit(&$0.preferences.audioCoach) }
    }

    var body: some View {
        let voices = WorkoutAudioCoach.availableVoices()
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                sectionTitle("COACH PERSONA (WITHU STYLE)")
                VStack(spacing: 8) {
                    ForEach(CoachPersona.allCases) { persona in
                        let selected = prefs.persona == persona
                        Button {
                            updateAudio { $0.persona = persona }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: persona == .highEnergy ? "flame.fill" : (persona == .technical ? "figure.strengthtraining.traditional" : "waveform"))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(selected ? Color.black : Theme.mint)
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(selected ? Theme.mint : Theme.mintTint))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(persona.rawValue)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(persona.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Theme.mint)
                                }
                            }
                            .padding(12)
                            .glassCard(cornerRadius: 16, highlighted: selected)
                        }
                        .buttonStyle(.plain)
                    }
                }

                sectionTitle("COACHING & VOICE")
                VStack(spacing: 13) {
                    Toggle("Master audio", isOn: Binding(get: { prefs.masterEnabled }, set: { v in updateAudio { $0.masterEnabled = v } }))
                    divider
                    Toggle("Voice coaching", isOn: Binding(get: { prefs.enabled }, set: { v in updateAudio { $0.enabled = v } }))
                    divider
                    Toggle("Duck background music", isOn: Binding(get: { prefs.musicDucking }, set: { v in updateAudio { $0.musicDucking = v } }))
                    divider
                    Toggle("Guided repetition counting", isOn: Binding(get: { prefs.guidedRepPacing }, set: { v in updateAudio { $0.guidedRepPacing = v } }))
                    divider
                    Toggle("Motion sensor rep assist", isOn: Binding(get: { prefs.motionRepAssist }, set: { v in updateAudio { $0.motionRepAssist = v } }))
                    divider
                    HStack {
                        Text("Coaching frequency")
                        Spacer()
                        Picker("Coaching frequency", selection: Binding(get: { prefs.frequency }, set: { v in updateAudio { $0.frequency = v } })) {
                            ForEach(CoachingFrequency.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .labelsHidden()
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Theme.textPrimary)
                .tint(Theme.mint)
                .padding(16)
                .glassCard(cornerRadius: 20)

                sectionTitle("SOUND EFFECTS & HAPTICS")
                VStack(spacing: 13) {
                    Toggle("Countdown chimes", isOn: Binding(get: { prefs.countdownSounds }, set: { v in updateAudio { $0.countdownSounds = v } }))
                    divider
                    Toggle("Repetition pacing cues", isOn: Binding(get: { prefs.repCueSounds }, set: { v in updateAudio { $0.repCueSounds = v } }))
                    divider
                    Toggle("Haptic feedback", isOn: Binding(get: { prefs.hapticsEnabled }, set: { v in updateAudio { $0.hapticsEnabled = v } }))
                }
                .font(.subheadline)
                .foregroundStyle(Theme.textPrimary)
                .tint(Theme.mint)
                .padding(16)
                .glassCard(cornerRadius: 20)

                sectionTitle("VOICE & LEVELS")
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Coach voice")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Picker("Voice", selection: Binding(get: { prefs.voiceIdentifier ?? "" }, set: { id in updateAudio { $0.voiceIdentifier = id.isEmpty ? nil : id } })) {
                            Text("Auto (Best Neural)").tag("")
                            ForEach(voices.prefix(16), id: \.identifier) { voice in
                                Text("\(voice.name) · \(WorkoutAudioCoach.qualityTag(voice))").tag(voice.identifier)
                            }
                        }
                        .labelsHidden()
                    }
                    divider
                    sliderRow("Speaking speed", value: "\(Int((prefs.speakingRate / 0.50 * 100).rounded()))%") {
                        Slider(value: Binding(get: { prefs.speakingRate }, set: { v in updateAudio { $0.speakingRate = v } }), in: 0.40...0.58)
                    }
                    divider
                    sliderRow("Coaching volume", value: "\(Int((prefs.speechVolume * 100).rounded()))%") {
                        Slider(value: Binding(get: { prefs.speechVolume }, set: { v in updateAudio { $0.speechVolume = v } }), in: 0...1)
                    }
                    divider
                    sliderRow("Sound effects volume", value: "\(Int((prefs.sfxVolume * 100).rounded()))%") {
                        Slider(value: Binding(get: { prefs.sfxVolume }, set: { v in updateAudio { $0.sfxVolume = v } }), in: 0...1)
                    }
                }
                .tint(Theme.mint)
                .padding(16)
                .glassCard(cornerRadius: 20)

                Button {
                    tester.configure(prefs)
                    tester.testSample()
                } label: {
                    Label("Preview Coach Voice", systemImage: "speaker.wave.2.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)

                Text(WorkoutAudioCoach.hasNeuralVoiceInstalled
                     ? "Neural voice detected on this iPhone. Auto mode automatically selects your highest-quality Premium or Enhanced voice."
                     : "Only Apple's robotic Compact voice is installed on this iPhone. For a natural human voice, download Ava (Premium) or Evan (Enhanced) for free in iOS Settings → Accessibility → Spoken Content → Voices — or toggle Voice coaching off to use crisp chimes & haptics only.")
                    .font(.caption)
                    .foregroundStyle(WorkoutAudioCoach.hasNeuralVoiceInstalled ? Theme.mint : Theme.textSecondary)
                    .padding(14)
                    .glassCard(cornerRadius: 16)
            }
            .padding(18)
            .padding(.bottom, 30)
        }
        .darkScreenBackground()
        .navigationTitle("Audio")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { tester.stopAll() }
    }

    private var divider: some View {
        Divider().overlay(Color.white.opacity(0.06))
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .tracking(0.8)
            .foregroundStyle(Theme.textSecondary)
            .padding(.leading, 4)
    }

    private func sliderRow<S: View>(_ title: String, value: String, @ViewBuilder slider: () -> S) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(value)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.mint)
            }
            slider()
        }
    }
}
