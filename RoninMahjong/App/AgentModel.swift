import Foundation
import MahjongEngine
import Observation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Whether Apple's language model on this device can play for the AI agents.
@MainActor
@Observable
final class AgentModel {
    enum Status {
        /// Not on this device, in this region or with this version of the system: never mention it.
        case unsupported
        /// The player can turn on Apple Intelligence in the system's settings.
        case turnedOff
        /// Turned on, but the system still has to download the model.
        case preparing
        case ready
    }

    private(set) var status = AgentModel.current()

    /// The status can change at any time, also while the app is on the screen.
    func refresh() {
        let now = AgentModel.current()
        if now != status { status = now }
    }

    private static func current() -> Status {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard case .unavailable(let reason) = SystemLanguageModel.default.availability else { return .ready }
            if reason == .appleIntelligenceNotEnabled { return .turnedOff }
            if reason == .modelNotReady { return .preparing }
        }
        #endif
        return .unsupported
    }
}

/// Puts the questions of the engine to Apple's language model. The engine checks the answers, and has a
/// bot decide where there is none.
struct AppleLanguageModel: MahjongEngine.LanguageModel {
    private struct Unsupported: Error {}

    func choose(_ question: ModelQuestion) async throws -> Int {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            // the model cannot write anything but one of the numbers
            let number = DynamicGenerationSchema(type: Int.self, guides: [.range(1...question.choices)])
            let decision = DynamicGenerationSchema(name: "Decision", properties: [
                DynamicGenerationSchema.Property(name: "choice", description: "The number of the best choice", schema: number),
            ])
            let schema = try GenerationSchema(root: decision, dependencies: [])
            var options = GenerationOptions()
            options.temperature = 0.5
            // Each question describes the whole table, so nothing is lost with a new session, and its
            // context can never fill up.
            let session = LanguageModelSession(model: SystemLanguageModel.default, instructions: question.instructions)
            let response = try await session.respond(to: question.prompt, schema: schema, options: options)
            return try response.content.value(Int.self, forProperty: "choice")
        }
        #endif
        throw Unsupported()
    }
}
