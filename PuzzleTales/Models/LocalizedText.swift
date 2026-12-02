import Foundation

/// A content string in several languages. Decodes from either a plain string
/// or a dictionary keyed by language code: {"en": "...", "zh-Hans": "...", "zh-Hant": "..."}.
struct LocalizedText: Decodable, Equatable {
    static let fallbackLanguage = "en"

    let values: [String: String]

    init(values: [String: String]) {
        self.values = values
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let text = try? container.decode(String.self) {
            values = [Self.fallbackLanguage: text]
        } else {
            values = try container.decode([String: String].self)
        }
    }

    /// Text in the language the app UI is currently using (follows the system
    /// language, or the per-app language chosen in iOS Settings).
    func resolved(for language: String = LocalizedText.currentLanguage) -> String {
        if let exact = values[language] { return exact }
        if let key = Self.matchingKey(for: language, in: values.keys), let text = values[key] { return text }
        if let english = values[Self.fallbackLanguage] { return english }
        return values.sorted { $0.key < $1.key }.first?.value ?? ""
    }

    static var currentLanguage: String {
        Bundle.main.preferredLocalizations.first ?? fallbackLanguage
    }

    /// zh-TW / zh-HK / zh-MO / zh-Hant-* map to zh-Hant; other Chinese to zh-Hans;
    /// everything else matches on the base language code.
    static func matchingKey<S: Sequence>(for language: String, in keys: S) -> String? where S.Element == String {
        let normalized = language.replacingOccurrences(of: "_", with: "-")
        let parts = normalized.split(separator: "-").map(String.init)
        guard let base = parts.first?.lowercased() else { return nil }
        let available = Array(keys)

        if base == "zh" {
            let traditional = parts.dropFirst().contains { ["Hant", "TW", "HK", "MO"].contains($0) }
            let wanted = traditional ? "zh-Hant" : "zh-Hans"
            return available.contains(wanted) ? wanted : available.first { $0.hasPrefix("zh") }
        }
        return available.first { $0.split(separator: "-").first?.lowercased() == base }
    }
}
