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

    func testSample() {
        AppSoundEngine.shared.play(.exerciseStart, prefs: preferences)
        speak("Next up, push-ups. Ten repetitions. Three, two, one, begin.", urgent: true)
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

    private func deliver(_ cue: GuidedCue) {
        switch cue {
        case .workoutIntro(let title, let count):
            AppSoundEngine.shared.play(.workoutStart, prefs: preferences)
            guard preferences.masterEnabled, preferences.enabled, preferences.frequency != .minimal else { return }
            speak("Starting \(title). \(count) \(count == 1 ? "exercise" : "exercises") today.", urgent: false)

        case .prepare(let name, let target, let reminder, let isNew):
            AppSoundEngine.shared.play(.confirm, prefs: preferences)
            guard preferences.masterEnabled, preferences.enabled else { return }
            var parts = [isNew ? "Next up, \(name). \(target)." : "\(name), next set. \(target)."]
            if let reminder, !reminder.isEmpty, preferences.frequency == .detailed || (preferences.frequency == .standard && isNew) {
                parts.append(reminder)
            }
            if preferences.frequency != .minimal {
                parts.append("Get ready.")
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
            speak("Begin.", urgent: true)

        case .repCount(let rep):
            AppSoundEngine.shared.play(.repPace, prefs: preferences)
            guard preferences.masterEnabled, preferences.enabled, preferences.guidedRepPacing, preferences.frequency != .minimal else { return }
            if !synthesizer.isSpeaking {
                speak("\(rep)", urgent: false)
            }

        case .timeRemaining(let seconds):
            AppSoundEngine.shared.play(.countdownTick, prefs: preferences)
            guard preferences.masterEnabled, preferences.enabled, preferences.frequency != .minimal else { return }
            speak("\(seconds) seconds remaining.", urgent: false)

        case .setComplete:
            AppSoundEngine.shared.play(.exerciseFinish, prefs: preferences)

        case .recovery(let seconds, let nextName):
            AppSoundEngine.shared.play(.recoveryStart, prefs: preferences)
            guard preferences.masterEnabled, preferences.enabled else { return }
            if let nextName {
                speak("Rest for \(seconds) seconds. Next exercise, \(nextName).", urgent: true)
            } else {
                speak("Rest for \(seconds) seconds.", urgent: true)
            }

        case .workoutComplete:
            AppSoundEngine.shared.play(.workoutComplete, prefs: preferences)
            guard preferences.masterEnabled, preferences.enabled else { return }
            speak("Workout complete. Strong work today.", urgent: true)
        }
    }

    private func speak(_ text: String, urgent: Bool) {
        guard preferences.masterEnabled, preferences.enabled, preferences.speechVolume > 0.02 else { return }
        if urgent && synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        activateAudioSession()
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = Float(max(0.38, min(0.62, preferences.speakingRate)))
        utterance.volume = Float(max(0.0, min(1.0, preferences.speechVolume)))
        utterance.preUtteranceDelay = 0.02
        utterance.postUtteranceDelay = 0.04
        if let id = preferences.voiceIdentifier, let chosen = AVSpeechSynthesisVoice(identifier: id) {
            utterance.voice = chosen
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: Locale.current.identifier) ?? AVSpeechSynthesisVoice(language: "en-US")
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
            try session.setCategory(.playback, mode: .voicePrompt, options: [.mixWithOthers, .duckOthers])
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
        return matching.isEmpty ? AVSpeechSynthesisVoice.speechVoices() : matching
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
        Form {
            Section {
                Toggle("Master audio", isOn: Binding(get: { prefs.masterEnabled }, set: { v in updateAudio { $0.masterEnabled = v } }))
                Toggle("Voice coaching", isOn: Binding(get: { prefs.enabled }, set: { v in updateAudio { $0.enabled = v } }))
                Toggle("Guided repetition counting", isOn: Binding(get: { prefs.guidedRepPacing }, set: { v in updateAudio { $0.guidedRepPacing = v } }))
                Toggle("Motion sensor rep assist", isOn: Binding(get: { prefs.motionRepAssist }, set: { v in updateAudio { $0.motionRepAssist = v } }))
                Picker("Coaching frequency", selection: Binding(get: { prefs.frequency }, set: { v in updateAudio { $0.frequency = v } })) {
                    ForEach(CoachingFrequency.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            } header: {
                Text("Master & voice")
            } footer: {
                Text("Spoken cues duck music briefly and play over Bluetooth headphones completely offline. Optional motion rep assist estimates repetitions from iPhone movement and always requires your confirmation before saving.")
            }

            Section("Sound effects & haptics") {
                Toggle("Countdown chimes", isOn: Binding(get: { prefs.countdownSounds }, set: { v in updateAudio { $0.countdownSounds = v } }))
                Toggle("Repetition pacing cues", isOn: Binding(get: { prefs.repCueSounds }, set: { v in updateAudio { $0.repCueSounds = v } }))
                Toggle("Haptic feedback", isOn: Binding(get: { prefs.hapticsEnabled }, set: { v in updateAudio { $0.hapticsEnabled = v } }))
            }

            Section("Voice & pacing") {
                Picker("Voice", selection: Binding(get: { prefs.voiceIdentifier ?? "" }, set: { id in updateAudio { $0.voiceIdentifier = id.isEmpty ? nil : id } })) {
                    Text("System default").tag("")
                    ForEach(voices.prefix(12), id: \.identifier) { voice in
                        Text("\(voice.name) (\(voice.language))").tag(voice.identifier)
                    }
                }
                VStack(alignment: .leading) {
                    HStack {
                        Text("Speaking speed")
                        Spacer()
                        Text("\(Int((prefs.speakingRate / 0.50 * 100).rounded()))%")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: Binding(get: { prefs.speakingRate }, set: { v in updateAudio { $0.speakingRate = v } }), in: 0.40...0.60)
                }
                VStack(alignment: .leading) {
                    HStack {
                        Text("Coaching volume")
                        Spacer()
                        Text("\(Int((prefs.speechVolume * 100).rounded()))%")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: Binding(get: { prefs.speechVolume }, set: { v in updateAudio { $0.speechVolume = v } }), in: 0...1)
                }
                VStack(alignment: .leading) {
                    HStack {
                        Text("Sound effects volume")
                        Spacer()
                        Text("\(Int((prefs.sfxVolume * 100).rounded()))%")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: Binding(get: { prefs.sfxVolume }, set: { v in updateAudio { $0.sfxVolume = v } }), in: 0...1)
                }
            }

            Section {
                Button("Test audio cue", systemImage: "speaker.wave.2.fill") {
                    tester.configure(prefs)
                    tester.testSample()
                }
            }
        }
        .darkListStyle()
        .navigationTitle("Audio coaching")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { tester.stopAll() }
    }
}
