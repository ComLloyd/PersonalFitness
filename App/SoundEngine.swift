import Foundation
import AVFoundation
import UIKit

/// Distinct procedural multi-harmonic sound effects for workouts, nutrition, and key confirmations.
/// Zero external paid assets, offline-first, respects master audio, SFX volume, and haptics settings.
enum AppSoundEffect {
    case workoutStart
    case countdownTick
    case exerciseStart
    case exerciseFinish
    case recoveryStart
    case recoveryEnd
    case repPace
    case foodLogged
    case barcodeScanned
    case activityLogged
    case personalRecord
    case workoutComplete
    case confirm
}

@MainActor
final class AppSoundEngine {
    static let shared = AppSoundEngine()

    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var format: AVAudioFormat?

    private let lightHaptic = UIImpactFeedbackGenerator(style: .light)
    private let mediumHaptic = UIImpactFeedbackGenerator(style: .medium)
    private let notifyHaptic = UINotificationFeedbackGenerator()

    private init() {}

    func play(_ effect: AppSoundEffect, prefs: AudioCoachPreferences) {
        if prefs.hapticsEnabled {
            triggerHaptic(for: effect)
        }
        guard prefs.masterEnabled, prefs.sfxVolume > 0.02 else { return }
        if effect == .countdownTick && !prefs.countdownSounds { return }
        if effect == .repPace && !prefs.repCueSounds { return }

        let notes = motif(for: effect)
        let gain = Float(max(0.0, min(1.0, prefs.sfxVolume)) * 0.24)
        scheduleMotif(notes: notes, gain: gain)
    }

    func stop() {
        player?.stop()
    }

    private struct ToneNote {
        let freq: Double
        let startOffset: Double
        let duration: Double
        let warmth: Double // second harmonic ratio
    }

    private func motif(for effect: AppSoundEffect) -> [ToneNote] {
        switch effect {
        case .workoutStart:
            return [
                ToneNote(freq: 440, startOffset: 0.00, duration: 0.14, warmth: 0.25),
                ToneNote(freq: 659.25, startOffset: 0.09, duration: 0.20, warmth: 0.30)
            ]
        case .countdownTick:
            return [ToneNote(freq: 698.46, startOffset: 0.00, duration: 0.075, warmth: 0.15)]
        case .exerciseStart:
            return [
                ToneNote(freq: 587.33, startOffset: 0.00, duration: 0.10, warmth: 0.20),
                ToneNote(freq: 880.00, startOffset: 0.07, duration: 0.18, warmth: 0.28)
            ]
        case .exerciseFinish:
            return [
                ToneNote(freq: 523.25, startOffset: 0.00, duration: 0.11, warmth: 0.25),
                ToneNote(freq: 659.25, startOffset: 0.08, duration: 0.11, warmth: 0.25),
                ToneNote(freq: 783.99, startOffset: 0.16, duration: 0.18, warmth: 0.30)
            ]
        case .recoveryStart:
            return [
                ToneNote(freq: 659.25, startOffset: 0.00, duration: 0.12, warmth: 0.22),
                ToneNote(freq: 493.88, startOffset: 0.10, duration: 0.20, warmth: 0.28)
            ]
        case .recoveryEnd:
            return [
                ToneNote(freq: 523.25, startOffset: 0.00, duration: 0.09, warmth: 0.20),
                ToneNote(freq: 783.99, startOffset: 0.08, duration: 0.16, warmth: 0.25)
            ]
        case .repPace:
            return [ToneNote(freq: 520.0, startOffset: 0.00, duration: 0.045, warmth: 0.10)]
        case .foodLogged:
            return [
                ToneNote(freq: 587.33, startOffset: 0.00, duration: 0.08, warmth: 0.20),
                ToneNote(freq: 880.00, startOffset: 0.06, duration: 0.12, warmth: 0.22)
            ]
        case .barcodeScanned:
            return [
                ToneNote(freq: 987.77, startOffset: 0.00, duration: 0.055, warmth: 0.10),
                ToneNote(freq: 1318.5, startOffset: 0.065, duration: 0.075, warmth: 0.10)
            ]
        case .activityLogged:
            return [
                ToneNote(freq: 440.00, startOffset: 0.00, duration: 0.11, warmth: 0.25),
                ToneNote(freq: 554.37, startOffset: 0.08, duration: 0.11, warmth: 0.25),
                ToneNote(freq: 659.25, startOffset: 0.16, duration: 0.18, warmth: 0.28)
            ]
        case .personalRecord:
            return [
                ToneNote(freq: 523.25, startOffset: 0.00, duration: 0.10, warmth: 0.28),
                ToneNote(freq: 659.25, startOffset: 0.08, duration: 0.10, warmth: 0.28),
                ToneNote(freq: 783.99, startOffset: 0.16, duration: 0.10, warmth: 0.28),
                ToneNote(freq: 1046.5, startOffset: 0.24, duration: 0.26, warmth: 0.32)
            ]
        case .workoutComplete:
            return [
                ToneNote(freq: 523.25, startOffset: 0.00, duration: 0.12, warmth: 0.30),
                ToneNote(freq: 659.25, startOffset: 0.10, duration: 0.12, warmth: 0.30),
                ToneNote(freq: 783.99, startOffset: 0.20, duration: 0.14, warmth: 0.30),
                ToneNote(freq: 1046.5, startOffset: 0.30, duration: 0.32, warmth: 0.35)
            ]
        case .confirm:
            return [ToneNote(freq: 740.0, startOffset: 0.00, duration: 0.055, warmth: 0.15)]
        }
    }

    private func triggerHaptic(for effect: AppSoundEffect) {
        switch effect {
        case .countdownTick, .repPace, .confirm:
            lightHaptic.impactOccurred()
        case .exerciseStart, .workoutStart, .recoveryEnd, .barcodeScanned:
            mediumHaptic.impactOccurred()
        case .exerciseFinish, .recoveryStart, .foodLogged, .activityLogged, .personalRecord, .workoutComplete:
            notifyHaptic.notificationOccurred(.success)
        }
    }

    private func scheduleMotif(notes: [ToneNote], gain: Float) {
        let sampleRate = 44_100.0
        guard let totalSec = notes.map({ $0.startOffset + $0.duration }).max(), totalSec > 0 else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true, options: [])

            if engine == nil {
                let eng = AVAudioEngine()
                let node = AVAudioPlayerNode()
                let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
                eng.attach(node)
                eng.connect(node, to: eng.mainMixerNode, format: fmt)
                try eng.start()
                engine = eng
                player = node
                format = fmt
            }
            guard let engine, let player, let format else { return }
            if !engine.isRunning { try engine.start() }

            let frameCount = AVAudioFrameCount(totalSec * sampleRate) + 64
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
            buffer.frameLength = frameCount
            guard let channel = buffer.floatChannelData?[0] else { return }

            for i in 0..<Int(frameCount) { channel[i] = 0 }

            for note in notes {
                let startSample = Int(note.startOffset * sampleRate)
                let length = Int(note.duration * sampleRate)
                for j in 0..<length {
                    let idx = startSample + j
                    guard idx < Int(frameCount) else { break }
                    let t = Double(j) / sampleRate
                    let frac = Double(j) / Double(max(1, length - 1))
                    // Smooth fast attack + natural exponential release
                    let attack = min(1.0, frac / 0.08)
                    let decay = pow(max(0, 1.0 - frac), 1.45)
                    let env = attack * decay
                    let fundamental = sin(2.0 * .pi * note.freq * t)
                    let harmonic = note.warmth * sin(2.0 * .pi * (note.freq * 2.0) * t)
                    channel[idx] += Float((fundamental + harmonic) * env) * gain
                }
            }

            player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            if !player.isPlaying { player.play() }
        } catch {
            return
        }
    }
}
