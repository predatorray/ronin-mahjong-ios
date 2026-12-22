import AVFoundation
import UIKit

/// Voices, sound effects and vibration.
@MainActor
final class Feedback {
    enum Effect: String { case tap, discard, draw, call, win, turn }

    private var players: [String: AVAudioPlayer] = [:]
    private let impact = UIImpactFeedbackGenerator(style: .light)
    private let thud = UIImpactFeedbackGenerator(style: .medium)
    private let notice = UINotificationFeedbackGenerator()

    init() {
        // .ambient follows the silent switch and leaves the player's own music alone
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    /// Say a line; returns its length in seconds, or 0 when voices are off.
    @discardableResult
    func speak(_ character: String, _ line: Character.Line, _ settings: AppSettings) -> TimeInterval {
        guard settings.voices, settings.voiceVolume > 0 else { return 0 }
        return start("voice_\(Character.find(character).id)_\(line.rawValue)", "m4a", volume: Float(settings.voiceVolume))
    }

    func play(_ effect: Effect, _ settings: AppSettings) {
        if settings.effects { _ = start("sfx_\(effect.rawValue)", "wav", volume: 0.6) }
        guard settings.haptics else { return }
        switch effect {
        case .tap, .draw: impact.impactOccurred(intensity: 0.6)
        case .discard, .call: thud.impactOccurred()
        case .turn: impact.impactOccurred()
        case .win: notice.notificationOccurred(.success)
        }
    }

    private func start(_ name: String, _ type: String, volume: Float) -> TimeInterval {
        if players[name] == nil {
            guard let url = Bundle.main.url(forResource: name, withExtension: type) else { return 0 }
            players[name] = try? AVAudioPlayer(contentsOf: url)
        }
        guard let player = players[name] else { return 0 }
        player.volume = volume
        player.currentTime = 0
        player.play()
        return player.duration
    }
}
