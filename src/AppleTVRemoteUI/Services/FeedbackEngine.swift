import AppKit
import AVFoundation
import Foundation

/// Force Touch haptic feedback + optional locally synthesized mechanical click sound.
@MainActor
public final class FeedbackEngine {
    public var hapticsEnabled: Bool = true
    public var clickSoundEnabled: Bool = false

    private var audioEngine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var clickBuffer: AVAudioPCMBuffer?

    public init() {}

    public func performTap() {
        if hapticsEnabled {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        if clickSoundEnabled {
            playMechanicalClick(pitch: 1.0)
        }
    }

    public func performStep() {
        if hapticsEnabled {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        if clickSoundEnabled {
            playMechanicalClick(pitch: 1.2)
        }
    }

    public func shutdown() {
        playerNode?.stop()
        audioEngine?.stop()
        playerNode = nil
        audioEngine = nil
        clickBuffer = nil
    }

    private func playMechanicalClick(pitch: Float) {
        ensureAudioReady()
        guard let player = playerNode, let buffer = clickBuffer, let engine = audioEngine, engine.isRunning else {
            return
        }
        let _ = pitch
        player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !player.isPlaying {
            player.play()
        }
    }

    private func ensureAudioReady() {
        if audioEngine != nil { return }
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let sampleRate = 44_100.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else {
            return
        }
        // Crisp 10ms damped click waveform — zero external asset files needed
        let frameCount = AVAudioFrameCount(sampleRate * 0.010)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            return
        }
        buffer.frameLength = frameCount
        if let samples = buffer.floatChannelData?[0] {
            for i in 0..<Int(frameCount) {
                let t = Double(i) / sampleRate
                let envelope = exp(-t * 420.0)
                let wave = sin(2.0 * .pi * 1650.0 * t) * 0.25 + sin(2.0 * .pi * 820.0 * t) * 0.12
                samples[i] = Float(wave * envelope)
            }
        }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.25
        do {
            try engine.start()
            self.audioEngine = engine
            self.playerNode = player
            self.clickBuffer = buffer
        } catch {
            // Audio unavailable (e.g., headless runner) — ignore safely
        }
    }
}
