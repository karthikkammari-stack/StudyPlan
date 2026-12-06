import Foundation

/// A deadline must not wait for a third-party SDK callback to cooperate with cancellation.
@MainActor enum GoogleCalendarAwait {
    static func run<Value>(seconds: Double, message: String, operation: @escaping @MainActor () async throws -> Value) async throws -> Value {
        let gate = Gate<Value>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                gate.continuation = continuation
                if Task.isCancelled { gate.finish(.failure(CancellationError())); return }
                gate.worker = Task { @MainActor in
                    do { gate.finish(.success(try await operation())) }
                    catch { gate.finish(.failure(error)) }
                }
                gate.deadline = Task { @MainActor in
                    do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
                    gate.finish(.failure(NSError(domain: "Ignite.Calendar", code: 2, userInfo: [NSLocalizedDescriptionKey: message])))
                }
            }
        } onCancel: {
            Task { @MainActor in gate.finish(.failure(CancellationError())) }
        }
    }
    private final class Gate<Value> {
        var continuation: CheckedContinuation<Value, Error>?
        var worker: Task<Void, Never>?
        var deadline: Task<Void, Never>?
        func finish(_ result: Result<Value, Error>) {
            guard let continuation else { return }
            self.continuation = nil
            worker?.cancel(); deadline?.cancel()
            worker = nil; deadline = nil
            continuation.resume(with: result)
        }
    }
}
