import AVFoundation
import Foundation

/// Sound effects synthesised at runtime: no audio assets, no licensing, and the
/// pitch can follow the combo streak. Tones are rendered offline into PCM
/// buffers and played through a small pool of player nodes so effects overlap.
///
/// Not main-actor bound: audio session activation, engine start, and synthesis
/// all run on a private serial queue so they never block the UI.
nonisolated final class SoundService: @unchecked Sendable {
    static let shared = SoundService()

    /// Every mutable member below is touched only on this queue.
    private let queue = DispatchQueue(label: "com.woodystudio.PuzzleTales.sound", qos: .userInitiated)

    private let engine = AVAudioEngine()
    private let sampleRate: Double = 44_100
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayerIndex = 0
    private var isPrepared = false

    private enum Waveform {
        case sine
        case triangle
    }

    private struct Tone {
        let waveform: Waveform
        let startFrequency: Double
        var endFrequency: Double? = nil
        let duration: Double
        let volume: Float
        var delay: Double = 0
    }

    // MARK: - Effects

    /// Lifting a block: a soft upward "woo".
    func playPickup() {
        play([Tone(waveform: .sine, startFrequency: 480, endFrequency: 680, duration: 0.10, volume: 0.09)])
    }

    /// Putting a block down without merging: a short "tick".
    func playDrop() {
        play([Tone(waveform: .triangle, startFrequency: 320, endFrequency: 150, duration: 0.07, volume: 0.16)])
    }

    /// Trying to drag off the board: a low, soft "thud".
    func playBounce() {
        play([Tone(waveform: .sine, startFrequency: 210, endFrequency: 120, duration: 0.12, volume: 0.12)])
    }

    /// Breaking a merged block apart: a quiet downward brush, never harsh.
    func playBreak() {
        play([Tone(waveform: .triangle, startFrequency: 900, endFrequency: 480, duration: 0.09, volume: 0.07)])
    }

    /// Two pieces joining: "bo – ling – ling", brighter and higher with the combo.
    func playMerge(combo: Int) {
        let pitch = Self.pitchFactor(forCombo: combo)
        play([
            Tone(waveform: .triangle, startFrequency: 523.25 * pitch, endFrequency: 784.0 * pitch, duration: 0.09, volume: 0.15),
            Tone(waveform: .sine, startFrequency: 1318.5 * pitch, duration: 0.20, volume: 0.14, delay: 0.07),
            Tone(waveform: .sine, startFrequency: 1760.0 * pitch, duration: 0.14, volume: 0.07, delay: 0.15)
        ])
    }

    /// Puzzle solved: a rising four-note arpeggio.
    func playWin() {
        let notes: [Double] = [523.25, 659.25, 783.99, 1046.5]
        play(notes.enumerated().map { index, frequency in
            Tone(waveform: .sine, startFrequency: frequency, duration: 0.18, volume: 0.14, delay: Double(index) * 0.09)
        })
    }

    /// Combo pitch rises 7% per step and caps at 1.6x.
    static func pitchFactor(forCombo combo: Int) -> Double {
        min(1.6, 1 + 0.07 * Double(max(combo, 1) - 1))
    }

    // MARK: - Playback

    private func play(_ tones: [Tone]) {
        queue.async { [self] in
            playOnQueue(tones)
        }
    }

    private func playOnQueue(_ tones: [Tone]) {
        guard let buffer = render(tones) else { return }
        prepareIfNeeded()
        guard engine.isRunning || startEngine() else { return }

        let player = players[nextPlayerIndex]
        nextPlayerIndex = (nextPlayerIndex + 1) % players.count
        player.stop()
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        player.play()
    }

    private func prepareIfNeeded() {
        guard !isPrepared else { return }
        isPrepared = true

        let session = AVAudioSession.sharedInstance()
        // Ambient: mixes with other audio and respects the silent switch.
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        for _ in 0..<8 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            players.append(player)
        }
    }

    @discardableResult
    private func startEngine() -> Bool {
        do {
            try engine.start()
            return true
        } catch {
            // A failed start leaves the engine stopped; the next sound retries.
            return false
        }
    }

    // MARK: - Synthesis

    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

    private func render(_ tones: [Tone]) -> AVAudioPCMBuffer? {
        guard !tones.isEmpty else { return nil }
        let total = tones.map { $0.delay + $0.duration }.max() ?? 0
        let frameCount = AVAudioFrameCount((total * sampleRate).rounded(.up))
        guard
            frameCount > 0,
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
            let samples = buffer.floatChannelData?[0]
        else {
            return nil
        }

        buffer.frameLength = frameCount
        for index in 0..<Int(frameCount) { samples[index] = 0 }

        for tone in tones {
            mix(tone, into: samples, frameCount: Int(frameCount))
        }

        // Soft clip so stacked tones never crackle.
        for index in 0..<Int(frameCount) {
            samples[index] = min(max(samples[index], -0.95), 0.95)
        }
        return buffer
    }

    private func mix(_ tone: Tone, into samples: UnsafeMutablePointer<Float>, frameCount: Int) {
        let startFrame = Int(tone.delay * sampleRate)
        let toneFrames = Int(tone.duration * sampleRate)
        guard startFrame < frameCount, toneFrames > 0 else { return }

        let attack = max(1, Int(0.008 * sampleRate))
        let end = tone.endFrequency ?? tone.startFrequency
        var phase = 0.0

        for offset in 0..<min(toneFrames, frameCount - startFrame) {
            let progress = Double(offset) / Double(toneFrames)
            let frequency = tone.startFrequency + (end - tone.startFrequency) * progress
            phase += 2 * Double.pi * frequency / sampleRate

            let wave: Double
            switch tone.waveform {
            case .sine:
                wave = sin(phase)
            case .triangle:
                wave = 2 / Double.pi * asin(sin(phase))
            }

            // 8 ms attack, exponential decay: no click at either end.
            let attackGain = Double(min(offset, attack)) / Double(attack)
            let decayGain = exp(-5 * progress)
            samples[startFrame + offset] += Float(wave * attackGain * decayGain) * tone.volume
        }
    }
}