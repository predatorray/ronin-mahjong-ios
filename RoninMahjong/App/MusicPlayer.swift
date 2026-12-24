import AVFoundation

/// The pieces that can play in the background of a game (Resources/Music).
enum MusicTrack: String, Codable, CaseIterable { case onsen, garden, flute, dojo, festival }

/// Repeats one piece of music, and fades it in and out.
@MainActor
final class MusicPlayer {
    private var player: AVAudioPlayer?
    private var track: MusicTrack?
    /// What should be heard now; nil is silence.
    private var wanted: (track: MusicTrack, volume: Float)?
    private var pausing: Task<Void, Never>?

    init() {
        let center = NotificationCenter.default
        // another app starts or stops playing
        center.addObserver(forName: AVAudioSession.silenceSecondaryAudioHintNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        // iOS pauses the music for a phone call; go on after it
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard type == AVAudioSession.InterruptionType.ended.rawValue else { return }
            MainActor.assumeIsolated { self?.update() }
        }
    }

    func play(_ track: MusicTrack, volume: Float) {
        wanted = (track, volume)
        update()
    }

    /// Fade out. The same piece goes on from there the next time.
    func pause() {
        wanted = nil
        update()
    }

    private func update() {
        // the player's own music or podcast goes first
        guard let wanted, !AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint else { return fadeOut() }
        pausing?.cancel()
        pausing = nil
        if track != wanted.track {
            player?.stop()
            player = Bundle.main.url(forResource: "music_\(wanted.track.rawValue)", withExtension: "m4a")
                .flatMap { try? AVAudioPlayer(contentsOf: $0) }
            player?.numberOfLoops = -1
            track = wanted.track
        }
        guard let player else { return }
        if player.isPlaying {
            player.setVolume(wanted.volume, fadeDuration: 0.2)
        } else {
            player.volume = 0
            player.play()
            player.setVolume(wanted.volume, fadeDuration: 1.5)
        }
    }

    private func fadeOut() {
        guard let player, player.isPlaying, pausing == nil else { return }
        player.setVolume(0, fadeDuration: 0.6)
        pausing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled else { return }
            player.pause()
            self?.pausing = nil
        }
    }
}
