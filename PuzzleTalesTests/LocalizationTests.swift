import Foundation
import Testing
@testable import PuzzleTales

struct LocalizationTests {
    private func text() -> LocalizedText {
        LocalizedText(values: [
            "en": "English",
            "zh-Hans": "简体",
            "zh-Hant": "繁體"
        ])
    }

    @Test func resolvesExactLanguage() {
        #expect(text().resolved(for: "en") == "English")
        #expect(text().resolved(for: "zh-Hans") == "简体")
        #expect(text().resolved(for: "zh-Hant") == "繁體")
    }

    @Test func chineseRegionsPickTheRightScript() {
        #expect(text().resolved(for: "zh-Hans-CN") == "简体")
        #expect(text().resolved(for: "zh-Hans-SG") == "简体")
        #expect(text().resolved(for: "zh-Hant-TW") == "繁體")
        #expect(text().resolved(for: "zh-Hant-HK") == "繁體")
        #expect(text().resolved(for: "zh-HK") == "繁體")
        #expect(text().resolved(for: "zh-MO") == "繁體")
        #expect(text().resolved(for: "zh-TW") == "繁體")
        #expect(text().resolved(for: "zh-CN") == "简体")
        #expect(text().resolved(for: "zh") == "简体")
    }

    @Test func otherLanguagesFallBackToEnglish() {
        #expect(text().resolved(for: "fr") == "English")
        #expect(text().resolved(for: "fr-FR") == "English")
    }

    @Test func otherLanguagesMatchBaseCode() {
        let values = LocalizedText(values: ["en": "English", "fr": "Français", "ja": "日本語"])
        #expect(values.resolved(for: "fr-CA") == "Français")
        #expect(values.resolved(for: "ja-JP") == "日本語")
    }

    @Test func decodesFromPlainStringOrDictionary() throws {
        struct Payload: Decodable { let caption: LocalizedText }
        let plain = try JSONDecoder().decode(Payload.self, from: Data(#"{"caption":"Hello"}"#.utf8))
        #expect(plain.caption.resolved(for: "en") == "Hello")
        #expect(plain.caption.resolved(for: "zh-Hant") == "Hello")

        let dictionary = try JSONDecoder().decode(Payload.self, from: Data(#"{"caption":{"en":"Hello","zh-Hans":"你好"}}"#.utf8))
        #expect(dictionary.caption.resolved(for: "zh-Hans") == "你好")
        // Another Chinese script is closer than English when the exact one is missing.
        #expect(dictionary.caption.resolved(for: "zh-Hant") == "你好")
    }

    @Test func everyBundledStoryFieldIsTranslatedIntoAllSixLanguages() throws {
        let url = try #require(Bundle.main.url(forResource: "stories", withExtension: "json", subdirectory: "GameContent"))
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let stories = try #require(json?["stories"] as? [[String: Any]])
        #expect(!stories.isEmpty)

        for story in stories {
            for key in ["title", "subtitle"] {
                let values = try #require(story[key] as? [String: String], "\(key) must be a language map")
                #expect(Set(values.keys) == ["en", "zh-Hans", "zh-Hant", "ja", "ko", "de"])
                #expect(values.values.allSatisfy { !$0.isEmpty })
            }
            for page in try #require(story["pages"] as? [[String: Any]]) {
                let captions = try #require(page["caption"] as? [String: String])
                #expect(Set(captions.keys) == ["en", "zh-Hans", "zh-Hant", "ja", "ko", "de"])
                #expect(captions.values.allSatisfy { !$0.isEmpty })
            }
        }
    }

    @Test func nonoLeafBoatHasShortCaptionsAndLocalizedHotspotHints() throws {
        let url = try #require(Bundle.main.url(forResource: "stories", withExtension: "json", subdirectory: "GameContent"))
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let stories = try #require(json?["stories"] as? [[String: Any]])
        let story = try #require(stories.first { $0["id"] as? String == "snail" })
        let pages = try #require(story["pages"] as? [[String: Any]])
        #expect(pages.count == 12)
        let languages: Set<String> = ["en", "zh-Hans", "zh-Hant", "ja", "ko", "de"]
        for page in pages {
            let captions = try #require(page["caption"] as? [String: String])
            let english = try #require(captions["en"])
            #expect(english.count <= 70)
            let hotspot = try #require(page["hotspot"] as? [String: Any])
            let hints = try #require(hotspot["hint"] as? [String: String])
            #expect(Set(hints.keys) == languages)
            #expect(hints.values.allSatisfy { !$0.isEmpty })
        }
    }

    @Test func gallerySaveLabelIsShortInGermanAndPreservesOtherTranslations() throws {
        for language in ["en", "zh-Hans", "zh-Hant", "ja", "ko", "de"] {
            let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            let label = bundle.localizedString(forKey: "gallery.save-to-photos", value: nil, table: nil)
            let fullLabel = bundle.localizedString(forKey: "Save to Photos", value: nil, table: nil)
            #expect(label != "gallery.save-to-photos")
            if language == "de" {
                #expect(label == "Speichern")
                #expect(fullLabel == "In Fotos speichern")
            } else {
                #expect(label == fullLabel)
            }
        }
    }

    @Test func appShipsAllSixLocalizations() {
        let localizations = Set(Bundle.main.localizations)
        #expect(localizations.isSuperset(of: ["en", "zh-Hans", "zh-Hant", "ja", "ko", "de"]))
    }
}