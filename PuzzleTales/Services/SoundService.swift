import AVFoundation
import Foundation

/// Sound effects synthesised at runtime: no audio assets, no licensing, and the
/// pitch can follow the combo streak. Tones are rendered offline into PCM
/// buffers and played through a small pool of player nodes so effects overlap.
///
/// A dedicated player node carries the background music: one looping
/// 16-second upbeat bed, rendered once and cached. Music and effects share the same
/// engine, audio session, and serial queue, so there is never a session fight.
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

    private var musicPlayer: AVAudioPlayerNode?
    private var musicBuffer: AVAudioPCMBuffer?
    private var isMusicPlaying = false
    private var wantsMusic = false
    private var musicToken = 0
    private let musicVolume: Float = 0.36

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

    private init() {
        // A call or another app may take the audio session. Restore the loop
        // afterwards; the view keeps `wantsMusic` as the source of truth.
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: nil
        ) { [weak self] notification in
            guard
                let self,
                let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                let type = AVAudioSession.InterruptionType(rawValue: rawType)
            else { return }

            switch type {
            case .began:
                setPlaybackActive(false)
            case .ended:
                let rawOptions = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                if AVAudioSession.InterruptionOptions(rawValue: rawOptions).contains(.shouldResume) {
                    setPlaybackActive(true)
                }
            @unknown default:
                break
            }
        }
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

    // MARK: - Background music

    /// Renders the loop ahead of time, so entering a puzzle starts music at
    /// once instead of waiting for synthesis. Safe to call repeatedly.
    func prepareBackgroundMusic() {
        queue.async { [self] in
            guard musicBuffer == nil else { return }
            musicBuffer = renderMusicLoop()
        }
    }

    /// Starts an endlessly looping bed of music. Repeated calls are no-ops,
    /// so moving between levels never restarts the melody.
    func startBackgroundMusic() {
        queue.async { [self] in
            wantsMusic = true
            startMusicOnQueue()
        }
    }

    /// Fades the music out and marks it as no longer wanted.
    func stopBackgroundMusic() {
        queue.async { [self] in
            wantsMusic = false
            stopMusicOnQueue(fadeOut: true)
        }
    }

    /// Background/foreground and audio interruptions. Keeps `wantsMusic` intact
    /// so the music returns automatically when the app becomes active again.
    func setPlaybackActive(_ active: Bool) {
        queue.async { [self] in
            if active {
                guard wantsMusic else { return }
                guard !isMusicPlaying || !engine.isRunning else { return }
                musicPlayer?.stop()
                isMusicPlaying = false
                startMusicOnQueue()
            } else {
                stopMusicOnQueue(fadeOut: false)
            }
        }
    }

    private func startMusicOnQueue() {
        // A quick exit/re-enter can arrive while the fade-out is still running.
        // Keep the loop going and simply fade back in instead of restarting it.
        if isMusicPlaying {
            musicToken += 1
            fadeMusic(to: musicVolume, duration: 1.0, token: musicToken)
            return
        }

        prepareIfNeeded()

        let buffer: AVAudioPCMBuffer
        if let cached = musicBuffer {
            buffer = cached
        } else if let rendered = renderMusicLoop() {
            musicBuffer = rendered
            buffer = rendered
        } else {
            return
        }

        guard engine.isRunning || startEngine(), let player = musicPlayer else { return }

        player.stop()
        player.volume = 0
        player.scheduleBuffer(buffer, at: nil, options: [.loops], completionHandler: nil)
        player.play()
        isMusicPlaying = true

        musicToken += 1
        fadeMusic(to: musicVolume, duration: 1.5, token: musicToken)
    }

    private func stopMusicOnQueue(fadeOut: Bool) {
        musicToken += 1
        let token = musicToken
        guard isMusicPlaying else { return }

        if !fadeOut {
            musicPlayer?.stop()
            musicPlayer?.volume = 0
            isMusicPlaying = false
            return
        }

        fadeMusic(to: 0, duration: 1.2, token: token) { [self] in
            guard musicToken == token else { return }
            musicPlayer?.stop()
            isMusicPlaying = false
        }
    }

    /// AVAudioPlayerNode has no built-in fade, so ramp its volume in small steps
    /// on the same queue. A token invalidates stale steps when playback changes.
    private func fadeMusic(to target: Float, duration: Double, token: Int, completion: (() -> Void)? = nil) {
        let steps = 24
        let from = musicPlayer?.volume ?? 0
        let interval = duration / Double(steps)

        for step in 1...steps {
            queue.asyncAfter(deadline: .now() + interval * Double(step)) { [self] in
                guard musicToken == token else { return }
                musicPlayer?.volume = from + (target - from) * Float(step) / Float(steps)
                if step == steps { completion?() }
            }
        }
    }

    // MARK: - Music synthesis

    /// An upbeat 16-second loop at 120 BPM: C -> Am -> F -> G, one bar each.
    /// Short plucks, an eighth-note arpeggio, and a music-box melody replace a
    /// sustained pad bed, so there is a pulse and a hook instead of a drone.
    private enum Music {
        static let loopSeconds = 16.0
        static let barSeconds = 4.0
        static let beat = 0.5
        static let eighth = 0.25

        /// Root plus four chord tones, low to high.
        static let chords: [[Double]] = [
            [130.81, 164.81, 196.00, 261.63, 329.63], // C
            [110.00, 164.81, 220.00, 261.63, 329.63], // Am
            [174.61, 220.00, 261.63, 349.23, 440.00], // F
            [196.00, 246.94, 293.66, 392.00, 493.88]  // G
        ]

        /// One note per beat, eight per bar. Zero is a rest, so each bar breathes.
        static let melody: [[Double]] = [
            [659.25, 587.33, 523.25, 587.33, 659.25, 783.99, 659.25, 0],
            [659.25, 523.25, 440.00, 523.25, 659.25, 880.00, 659.25, 0],
            [698.46, 659.25, 587.33, 523.25, 587.33, 698.46, 880.00, 0],
            [783.99, 698.46, 587.33, 659.25, 783.99, 880.00, 783.99, 0]
        ]

        /// Chord-tone indices, repeated twice per bar for an up/down bounce.
        static let arpeggio: [Int] = [2, 3, 4, 3, 1, 2, 3, 4]

        static let padDuration = 2.6
        static let pluckDuration = 0.28
        static let bassDuration = 0.35
        static let leadDuration = 0.7

        static let padVolume: Float = 0.010
        static let bassVolume: Float = 0.055
        static let arpVolume: Float = 0.038
        static let arpAccent: Float = 0.055
        static let leadVolume: Float = 0.062

        /// Short plucks carry far less RMS than a sustained bed; keep the loop
        /// at roughly the same loudness as the old music.
        static let gain: Float = 1.9
    }

    /// Renders exactly one cycle. Every note is written with wrap-around
    /// indexing, so pluck tails and the lead echo that run past 16s land at the
    /// start. The result is periodic by construction: no seam, no doubled
    /// notes, no fade at the loop point. Rendered once, then cached.
    /// Internal rather than private so tests can check length and headroom.
    func renderMusicLoop() -> AVAudioPCMBuffer? {
        let loopFrames = Int(Music.loopSeconds * sampleRate)
        guard loopFrames > 0 else { return nil }
        var loop = [Float](repeating: 0, count: loopFrames)

        /// A decaying tone with a click-free attack; `harmonics` shapes timbre.
        func addTone(start: Double, frequency: Double, duration: Double,
                     harmonics: [(Double, Double)], attack: Double,
                     decay: Double, volume: Float) {
            let first = Int(start * sampleRate)
            let frames = Int(duration * sampleRate)
            for offset in 0..<frames {
                let t = Double(offset) / sampleRate
                let phase = 2 * .pi * frequency * t
                var wave = sin(phase)
                for (ratio, gain) in harmonics { wave += gain * sin(ratio * phase) }
                let envelope = min(1, t / attack) * exp(-decay * t)
                loop[(first + offset) % loopFrames] += Float(wave * envelope) * volume
            }
        }

        /// Thin chord glue: fast cosine attack, no detune, no lingering drone.
        func addPad(start: Double, frequency: Double, volume: Float) {
            let duration = Music.padDuration
            let first = Int(start * sampleRate)
            let frames = Int(duration * sampleRate)
            let attack = 0.10
            let release = 0.8
            for offset in 0..<frames {
                let t = Double(offset) / sampleRate
                let envelope: Double
                if t < attack {
                    envelope = 0.5 - 0.5 * cos(.pi * t / attack)
                } else if t > duration - release {
                    envelope = 0.5 + 0.5 * cos(.pi * (t - duration + release) / release)
                } else {
                    envelope = 1
                }
                let phase = 2 * .pi * frequency * t
                let wave = sin(phase) + 0.20 * sin(2 * phase)
                loop[(first + offset) % loopFrames] += Float(wave * envelope) * volume
            }
        }

        let pluckHarmonics = [(2.0, 0.35), (3.0, 0.08)]
        let bassHarmonics = [(2.0, 0.25)]
        let leadHarmonics = [(2.0, 0.30), (3.01, 0.08), (4.02, 0.02)]

        for bar in 0..<Int(Music.loopSeconds / Music.barSeconds) {
            let chord = Music.chords[bar % Music.chords.count]
            let start = Double(bar) * Music.barSeconds

            // Glue: only the upper three chord tones, one octave up.
            for index in 1...3 {
                addPad(start: start, frequency: chord[index] * 2, volume: Music.padVolume)
            }

            // Oom-pah: a short root pluck on every beat.
            for beatIndex in 0..<Int(Music.barSeconds / Music.beat) {
                addTone(start: start + Double(beatIndex) * Music.beat,
                        frequency: chord[0], duration: Music.bassDuration,
                        harmonics: bassHarmonics, attack: 0.004, decay: 9,
                        volume: Music.bassVolume)
            }

            // Marimba eighth notes, accented on every second beat.
            for step in 0..<Int(Music.barSeconds / Music.eighth) {
                let at = start + Double(step) * Music.eighth
                let note = chord[Music.arpeggio[step % Music.arpeggio.count]] * 2
                addTone(start: at, frequency: note, duration: Music.pluckDuration,
                        harmonics: pluckHarmonics, attack: 0.004, decay: 14,
                        volume: step % 4 == 0 ? Music.arpAccent : Music.arpVolume)
            }

            // Melodic hook with one short echo; no reverb-like tail.
            let phrase = Music.melody[bar % Music.melody.count]
            for (index, frequency) in phrase.enumerated() where frequency > 0 {
                let at = start + Double(index) * Music.beat
                addTone(start: at, frequency: frequency, duration: Music.leadDuration,
                        harmonics: leadHarmonics, attack: 0.003, decay: 7,
                        volume: Music.leadVolume)
                addTone(start: at + 0.18, frequency: frequency, duration: Music.leadDuration,
                        harmonics: leadHarmonics, attack: 0.003, decay: 7,
                        volume: Music.leadVolume * 0.10)
            }
        }

        guard
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(loopFrames)),
            let samples = buffer.floatChannelData?[0]
        else { return nil }

        buffer.frameLength = AVAudioFrameCount(loopFrames)
        for index in 0..<loopFrames {
            samples[index] = min(max(loop[index] * Music.gain, -0.95), 0.95)
        }
        return buffer
    }

    // MARK: - Effect playback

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

        let music = AVAudioPlayerNode()
        engine.attach(music)
        engine.connect(music, to: engine.mainMixerNode, format: format)
        musicPlayer = music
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

    // MARK: - Effect synthesis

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
