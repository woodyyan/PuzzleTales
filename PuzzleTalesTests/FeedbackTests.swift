import AVFoundation
import Foundation
import Testing
@testable import PuzzleTales

@MainActor
struct FeedbackTests {
    private let grid3 = GridSize(columns: 3, rows: 3)

    @Test func comboPitchRisesAndCaps() {
        #expect(SoundService.pitchFactor(forCombo: 0) == 1)
        #expect(SoundService.pitchFactor(forCombo: 1) == 1)
        #expect(abs(SoundService.pitchFactor(forCombo: 2) - 1.07) < 0.0001)
        #expect(SoundService.pitchFactor(forCombo: 9) == 1.56)
        #expect(SoundService.pitchFactor(forCombo: 50) == 1.6)
    }

    @Test func moveResultTellsMergeFromBreak() throws {
        // Swap cells 0/1 back -> joins rise: a merge.
        let nearly = [1, 0, 2, 3, 4, 5, 6, 7, 8]
        let merge = try #require(PuzzleEngine.translateGroup(nearly, grid: grid3, group: [0], columnOffset: 1, rowOffset: 0))
        #expect(merge.merged)
        #expect(!merge.brokeApart)

        // Pull a piece out of the big solved block -> joins fall: a break.
        let broken = try #require(PuzzleEngine.translateGroup(nearly, grid: grid3, group: [4], columnOffset: 0, rowOffset: 1))
        #expect(broken.brokeApart)
        #expect(!broken.merged)
    }

    @Test func bestComboIsRecordedOnlyWhenBeaten() {
        let store = ProgressStore(defaults: UserDefaults(suiteName: UUID().uuidString)!, storageKey: "combo")
        #expect(store.bestCombo(for: "a") == 0)
        #expect(store.recordBestCombo(levelID: "a", combo: 3))
        #expect(!store.recordBestCombo(levelID: "a", combo: 2))
        #expect(!store.recordBestCombo(levelID: "a", combo: 3))
        #expect(store.recordBestCombo(levelID: "a", combo: 5))
        #expect(store.bestCombo(for: "a") == 5)
        #expect(!store.recordBestCombo(levelID: "a", combo: 0))
    }

    @Test func bestComboPersistsAcrossLaunches() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        ProgressStore(defaults: defaults, storageKey: "p").recordBestCombo(levelID: "mail-01", combo: 4)
        #expect(ProgressStore(defaults: defaults, storageKey: "p").bestCombo(for: "mail-01") == 4)
    }

    @Test func olderSavesWithoutCombosStillLoad() throws {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        defaults.set(Data(#"{"starsByLevelID":{"mail-01":3}}"#.utf8), forKey: "old")
        let store = ProgressStore(defaults: defaults, storageKey: "old")
        #expect(store.stars(for: "mail-01") == 3)
        #expect(store.bestCombo(for: "mail-01") == 0)
    }

    @Test func soundSettingDefaultsOnAndPersists() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let settings = SettingsStore(defaults: defaults)
        #expect(settings.soundEnabled)
        settings.soundEnabled = false
        #expect(!SettingsStore(defaults: defaults).soundEnabled)
    }

    @Test func everySoundEffectRendersWithoutCrashing() {
        let sound = SoundService.shared
        sound.playPickup()
        sound.playDrop()
        sound.playBounce()
        sound.playBreak()
        for combo in 1...12 { sound.playMerge(combo: combo) }
        sound.playWin()
    }

    @Test func backgroundMusicLoopIsCompleteAndHasHeadroom() throws {
        let buffer = try #require(SoundService.shared.renderMusicLoop())
        #expect(buffer.frameLength == AVAudioFrameCount(16 * 44_100))
        let samples = try #require(buffer.floatChannelData?[0])
        var peak: Float = 0
        for index in 0..<Int(buffer.frameLength) {
            peak = max(peak, abs(samples[index]))
        }
        #expect(peak > 0.1)     // not silent
        #expect(peak <= 0.95)   // no clipping
    }
}
