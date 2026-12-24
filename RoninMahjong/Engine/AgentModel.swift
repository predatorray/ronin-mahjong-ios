import Foundation
import Observation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple's language model on this device, which plays for the AI agents. The engine writes the
/// questions, checks the answers and has a bot decide where there is none (core/src/agent.ts).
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
    @ObservationIgnored private var asking: [Int: Task<Void, Never>] = [:]

    /// The status can change at any time, also while the app is on the screen.
    func refresh() {
        let now = AgentModel.current()
        if now != status { status = now }
    }

    /// Hands over the number of the model's choice, or nil when it has none.
    func ask(_ question: ModelQuestion, answer: @escaping @MainActor (Int?) -> Void) {
        asking[question.id] = Task {
            var choice: Int?
            do {
                choice = try await AgentModel.choose(question)
            } catch {
                print("agent:", error)
            }
            // an id that was taken back can already stand for another question
            guard !Task.isCancelled else { return }
            asking[question.id] = nil
            answer(choice)
        }
    }

    func forget(_ id: Int) {
        asking.removeValue(forKey: id)?.cancel()
    }

    /// The engine has started again and knows nothing of its earlier questions.
    func forgetAll() {
        asking.values.forEach { $0.cancel() }
        asking = [:]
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

    private struct Unsupported: Error {}

    private static func choose(_ question: ModelQuestion) async throws -> Int {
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
