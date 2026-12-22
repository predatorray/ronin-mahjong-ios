import Foundation

/// A language the app is translated to.
enum Language: String, CaseIterable, Codable, Identifiable {
    case en
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case ja

    var id: String { rawValue }

    /// The language's name in the language itself.
    var label: String {
        switch self {
        case .en: return "English"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .ja: return "日本語"
        }
    }

    /// The best match for the languages of the system, most preferred first.
    static func detect(_ tags: [String] = Locale.preferredLanguages) -> Language {
        for tag in tags {
            let parts = tag.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" })
            guard let first = parts.first else { continue }
            switch first {
            case "ja": return .ja
            case "en": return .en
            case "zh", "yue":
                if parts.contains("hans") { return .zhHans }
                if parts.contains("hant") || first == "yue" { return .zhHant }
                let traditional: Set<Substring> = ["tw", "hk", "mo"]
                return parts.contains(where: traditional.contains) ? .zhHant : .zhHans
            default: continue
            }
        }
        return .en
    }
}

/// The messages, one dictionary for each language (Strings+*.swift).
enum Strings {
    static func table(_ language: Language) -> [String: String] {
        switch language {
        case .en: return en
        case .zhHans: return zhHans
        case .zhHant: return zhHant
        case .ja: return ja
        }
    }
}

/// Looks up messages in one language: `t("lobby.room", ["code": "abc"])`.
struct Localizer: Equatable {
    let language: Language

    func callAsFunction(_ key: String, _ values: [String: Any] = [:]) -> String {
        guard var text = lookup(key) else {
            assertionFailure("no message for \(key)")
            return key
        }
        for (name, value) in values {
            text = text.replacingOccurrences(of: "{\(name)}", with: "\(value)")
        }
        return text
    }

    private func lookup(_ key: String) -> String? {
        Strings.table(language)[key] ?? Strings.en[key]
    }

    /// The name of a yaku; the engine's English name when there is no translation.
    func yaku(_ id: String, fallback: String) -> String {
        lookup("yaku.\(id)") ?? fallback
    }

    /// "mangan", "haneman", ...
    func limit(_ name: String) -> String {
        lookup("limit.\(name)") ?? name
    }

    func wind(_ wind: Int) -> String {
        self("wind.\(wind)")
    }

    /// "East 1" or 東1局
    func round(wind roundWind: Int, kyoku: Int) -> String {
        self("table.round", ["wind": wind(roundWind), "n": kyoku])
    }

    /// Points with thousands separators.
    func points(_ n: Int) -> String {
        let digits = String(abs(n))
        var out = ""
        for (i, c) in digits.enumerated() {
            if i > 0 && (digits.count - i) % 3 == 0 { out.append(",") }
            out.append(c)
        }
        return n < 0 ? "-" + out : out
    }

    func signedPoints(_ n: Int) -> String {
        n > 0 ? "+" + points(n) : n == 0 ? "±0" : points(n)
    }
}
