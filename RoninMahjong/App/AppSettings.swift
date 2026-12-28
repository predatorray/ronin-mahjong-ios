import Foundation
import MahjongEngine

/// The player's preferences, kept in UserDefaults.
struct AppSettings: Codable, Equatable {
    enum TileStyle: String, Codable, CaseIterable { case ivory, black }
    enum BotSpeed: String, Codable, CaseIterable {
        case fast, normal, slow
        /// How long bots think on average.
        var pace: Duration {
            switch self {
            case .fast: return .milliseconds(1000)
            case .normal: return .milliseconds(1700)
            case .slow: return .milliseconds(2700)
            }
        }
    }

    var name = ""
    var avatar = "sakura"
    /// nil follows the language of the system.
    var language: Language?
    var tileStyle = TileStyle.ivory
    var tileLabels = false
    var quickDiscard = false
    var autoRiichiDiscard = true
    var botSpeed = BotSpeed.normal
    var botLevel = BotLevel.normal
    var voices = true
    var voiceVolume = 1.0
    var effects = true
    var haptics = true
    var music = true
    var musicVolume = 0.5
    var musicTrack = MusicTrack.onsen
    var rules = RuleConfig()
    /// The rules of the real table that the score calculator is used at.
    var calculatorRules = RuleConfig()

    init() {}

    /// Values that are missing or unknown (saved by another version of the app) keep their default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let v = try? c.decode(T.self, forKey: key) { value = v }
        }
        read(.name, &name)
        read(.avatar, &avatar)
        language = (try? c.decodeIfPresent(Language.self, forKey: .language)) ?? nil
        read(.tileStyle, &tileStyle)
        read(.tileLabels, &tileLabels)
        read(.quickDiscard, &quickDiscard)
        read(.autoRiichiDiscard, &autoRiichiDiscard)
        read(.botSpeed, &botSpeed)
        read(.botLevel, &botLevel)
        read(.voices, &voices)
        read(.voiceVolume, &voiceVolume)
        read(.effects, &effects)
        read(.haptics, &haptics)
        read(.music, &music)
        read(.musicVolume, &musicVolume)
        read(.musicTrack, &musicTrack)
        read(.rules, &rules)
        read(.calculatorRules, &calculatorRules)
    }

    private static let key = "settings"

    static func load(from defaults: UserDefaults = .standard) -> AppSettings {
        guard let data = defaults.data(forKey: key) else { return AppSettings() }
        return (try? JSONDecoder().decode(AppSettings.self, from: data)) ?? AppSettings()
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: AppSettings.key) }
    }
}
