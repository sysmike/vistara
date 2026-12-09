import Foundation
import Testing

@testable import RDPKit

/// A session nobody can see asks the server to stop sending its screen, and
/// to send all of it again when it can be seen (#103). The test server logs
/// each Suppress Output PDU it receives.
@Suite(.serialized, .enabled(if: TestHost.isTestServer, "Needs the test server from scripts/run-test-server.sh"),
       .timeLimit(.minutes(1)))
struct SuppressOutputIntegrationTests {
    static func pdusTheServerSaw() -> [String] {
        guard let path = TestHost.environment["VISTARA_TEST_SERVER_LOG"],
            let log = try? String(contentsOfFile: path, encoding: .utf8)
        else { return [] }
        return log.split(separator: "\n").compactMap { line in
            line.range(of: "vistara-suppress ").map { String(line[$0.upperBound...]) }
        }
    }

    /// Polls until the server has logged `expected` after the first `skipping`
    /// lines. Other suites connect at the same time; only this one and
    /// `aHiddenSessionSurvivesTheServerResizingItAsItConnects` send Suppress
    /// Output, and that one only `allow=0`.
    private static func waitForServer(
        toSee expected: String, after skipping: Int, while handle: SessionHandle
    ) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if Self.pdusTheServerSaw().dropFirst(skipping).contains(expected) { return true }
            _ = handle.poll(timeoutMilliseconds: 100)
        }
        return false
    }

    /// What the session did, step by step, on a thread of its own (#213).
    private struct Steps: Sendable {
        var result: SessionHandle.ConnectResult
        var sentHide = false
        var serverSawHide = false
        var sentShow = false
        var serverSawShow = false
        var width = 0
        var height = 0
        var covered: RDPFramebuffer.Rect?
    }

    @Test func hidingAndShowingASessionStopsAndResumesItsScreen() async throws {
        let outcome = try await onOwnThread { () -> Steps? in
            guard let handle = SessionHandle() else { return nil }
            var steps = Steps(result: handle.connect(to: TestHost.target()) { _ in true })
            defer { handle.disconnect() }
            let before = Self.pdusTheServerSaw().count

            steps.sentHide = handle.send(.displayUpdates(false))
            steps.serverSawHide = Self.waitForServer(toSee: "allow=0", after: before, while: handle)
            while handle.takeDirtyRect() != nil {}

            steps.sentShow = handle.send(.displayUpdates(true))
            steps.serverSawShow = Self.waitForServer(toSee: "allow=1", after: before, while: handle)

            // Resuming repaints the whole desktop.
            steps.width = handle.framebufferWidth
            steps.height = handle.framebufferHeight
            let deadline = Date().addingTimeInterval(5)
            while Date() < deadline {
                _ = handle.poll(timeoutMilliseconds: 100)
                while let rect = handle.takeDirtyRect() {
                    steps.covered = steps.covered.map { $0.union(rect) } ?? rect
                }
                if let covered = steps.covered, covered.width >= steps.width, covered.height >= steps.height { break }
            }
            return steps
        }
        let steps = try #require(outcome)
        #expect(steps.result == .connected)
        #expect(steps.sentHide)
        #expect(steps.serverSawHide)
        #expect(steps.sentShow)
        #expect(steps.serverSawShow)
        let rect = try #require(steps.covered, "no picture after resuming")
        #expect(rect.x == 0 && rect.y == 0 && rect.width >= steps.width && rect.height >= steps.height)
    }
}
