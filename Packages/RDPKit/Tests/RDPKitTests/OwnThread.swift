import Foundation

@testable import RDPKit

/// Runs `work` on a thread of its own and waits for it without holding one
/// of the test run's shared threads (#213). A test that connects and polls
/// blocks for seconds; on a shared thread it keeps other tests from
/// resuming meanwhile.
///
/// `work` must not record issues itself: `#expect` and `#require` belong to
/// the test's own context, so it returns what it saw and the test checks it.
func onOwnThread<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { continuation in
        let thread = Thread { continuation.resume(with: Result { try work() }) }
        thread.name = "Vistara test session"
        thread.start()
    }
}

/// A handle passed between a test and the thread that polls it. Only one of
/// them uses it at a time: the test waits for each step on the thread.
struct HandedHandle: @unchecked Sendable {
    let handle: SessionHandle
}

/// Connects to `target` on a thread of its own and returns the handle with
/// the result, for a test that goes on with it step by step.
func connectOnOwnThread(to target: SessionHandle.Target) async throws -> (SessionHandle, SessionHandle.ConnectResult)? {
    let connected = try await onOwnThread { () -> (HandedHandle, SessionHandle.ConnectResult)? in
        guard let handle = SessionHandle() else { return nil }
        return (HandedHandle(handle: handle), handle.connect(to: target) { _ in true })
    }
    return connected.map { ($0.0.handle, $0.1) }
}
