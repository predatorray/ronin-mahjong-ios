import Foundation

/// Everything that has to do with a game runs here, one thing after the other.
@globalActor
actor EngineActor {
    static let shared = EngineActor()
}

/// The result of some work, or nil if it fails, takes too long or the task is cancelled. Does not
/// wait for work that goes on nevertheless.
func result<Value: Sendable>(within limit: Duration, of work: @escaping @Sendable () async throws -> Value) async -> Value? {
    let (results, continuation) = AsyncStream<Value?>.makeStream()
    let tasks = [
        Task { _ = continuation.yield(try? await work()) },
        Task {
            try? await Task.sleep(for: limit)
            continuation.yield(nil)
        },
    ]
    defer { tasks.forEach { $0.cancel() } }
    for await result in results { return result }
    return nil
}

/// Like `map`, but uses all processor cores.
func concurrentMap<T, Result: Sendable>(
    _ values: some RandomAccessCollection<T> & Sendable, _ transform: @Sendable (T) throws -> Result
) rethrows -> [Result] {
    let results = Results<Result>()
    DispatchQueue.concurrentPerform(iterations: values.count) { i in
        let value = values[values.index(values.startIndex, offsetBy: i)]
        let result = Swift.Result { try transform(value) }
        results.set(result, at: i)
    }
    return try (0..<values.count).map { try results[$0].get() }
}

private final class Results<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Int: Result<Value, any Error>] = [:]

    func set(_ value: Result<Value, any Error>, at index: Int) {
        lock.withLock { values[index] = value }
    }

    subscript(index: Int) -> Result<Value, any Error> { lock.withLock { values[index]! } }
}
