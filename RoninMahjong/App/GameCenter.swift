import GameKit
import UIKit

/// The player's Game Center account. Online games need it: Game Center brings the players of a room
/// together and connects their devices.
@MainActor
final class GameCenter {
    enum Problem: Equatable {
        /// The player has not signed in.
        case signedOut
        /// The account must not play with others, for example because of Screen Time.
        case restricted
        /// What the system says, in its own words.
        case other(String)
    }

    private var waiting: [CheckedContinuation<Problem?, Never>] = []

    var isReady: Bool { GKLocalPlayer.local.isAuthenticated && !GKLocalPlayer.local.isMultiplayerGamingRestricted }

    /// Signs the player in. The system may show its own screens for that. Returns nil once online games
    /// are possible.
    func signIn() async -> Problem? {
        if GKLocalPlayer.local.isAuthenticated { return problem(nil) }
        return await withCheckedContinuation { continuation in
            waiting.append(continuation)
            // setting the handler starts it, also after a failure
            GKLocalPlayer.local.authenticateHandler = { [weak self] screen, error in
                MainActor.assumeIsolated { self?.answered(screen, error) }
            }
        }
    }

    /// GameKit calls this again whenever something changes, even long after the player has signed in.
    private func answered(_ screen: UIViewController?, _ error: Error?) {
        if let screen {
            guard !waiting.isEmpty, let top = GameCenter.topController else { return }
            top.present(screen, animated: true)
            return
        }
        let result = problem(error)
        waiting.forEach { $0.resume(returning: result) }
        waiting = []
    }

    private func problem(_ error: Error?) -> Problem? {
        let player = GKLocalPlayer.local
        if player.isAuthenticated { return player.isMultiplayerGamingRestricted ? .restricted : nil }
        guard let error else { return .signedOut }
        switch (error as? GKError)?.code {
        case .cancelled, .notAuthenticated: return .signedOut
        default: return .other(error.localizedDescription)
        }
    }

    private static var topController: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var top = (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}
