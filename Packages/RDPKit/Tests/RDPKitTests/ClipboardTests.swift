import Foundation
import Testing

@testable import RDPKit

@Suite
struct ClipboardTextTests {
    @Test func theMacsLineFeedsBecomeCarriageReturnLineFeeds() {
        #expect(RDPClipboardText.toRemote("a\nb\n") == "a\r\nb\r\n")
        // Already there: not doubled.
        #expect(RDPClipboardText.toRemote("a\r\nb") == "a\r\nb")
        #expect(RDPClipboardText.toRemote("Grüße ✓") == "Grüße ✓")
    }

    @Test func windowsLineEndingsBecomeLineFeeds() {
        #expect(RDPClipboardText.fromRemote("a\r\nb\rc\n") == "a\nb\nc\n")
        #expect(RDPClipboardText.fromRemote("") == "")
    }
}

/// The clipboard against the test server, which offers a known text and
/// reports what it receives.
@Suite(.serialized, .enabled(if: TestHost.isTestServer, "Needs the test server from scripts/run-test-server.sh"),
       .timeLimit(.minutes(2)))
struct ClipboardIntegrationTests {
    /// What the test server offers, as the Mac sees it.
    static let serverText = "Grüße aus dem Testserver ✓\nZweite Zeile"

    /// Texts the test server received, decoded from the hex it logs.
    static func textsTheServerReceived() -> [String] {
        guard let path = TestHost.environment["VISTARA_TEST_SERVER_LOG"],
            let log = try? String(contentsOfFile: path, encoding: .utf8)
        else { return [] }
        return log.split(separator: "\n").compactMap { line in
            guard let marker = line.range(of: "vistara-clipboard from-client ") else { return nil }
            let hex = Array(line[marker.upperBound...])
            var bytes: [UInt8] = []
            var index = 0
            while index + 1 < hex.count, let byte = UInt8(String(hex[index...index + 1]), radix: 16) {
                bytes.append(byte)
                index += 2
            }
            let units = stride(from: 0, to: bytes.count - 1, by: 2).map {
                UInt16(bytes[$0]) | UInt16(bytes[$0 + 1]) << 8
            }
            return String(decoding: units.prefix { $0 != 0 }, as: UTF16.self)
        }
    }

    /// What a session saw of the clipboard, on a thread of its own (#213).
    private struct Seen: Sendable {
        var result: SessionHandle.ConnectResult
        var received: String?
        var clipboardConnected: Bool
        var bytesSent: UInt64
    }

    /// Connects, offers `text` if given, and polls for `seconds`, or until
    /// the server's text arrives when `untilReceived`.
    private func watch(
        sharing: Bool, offering text: String? = nil, seconds: TimeInterval, untilReceived: Bool
    ) async throws -> Seen {
        let seen = try await onOwnThread { () -> Seen? in
            guard let handle = SessionHandle() else { return nil }
            var target = TestHost.target()
            target.sharesClipboard = sharing
            let result = handle.connect(to: target) { _ in true }
            defer { handle.disconnect() }
            if let text { _ = handle.send(.clipboardText(text)) }
            var received: String?
            let deadline = Date().addingTimeInterval(seconds)
            while !(untilReceived && received != nil), Date() < deadline, handle.poll(timeoutMilliseconds: 100) {
                received = received ?? handle.takeRemoteClipboardText()
            }
            return Seen(
                result: result, received: received, clipboardConnected: handle.clipboardConnected,
                bytesSent: handle.clipboardBytesSent
            )
        }
        let outcome = try #require(seen)
        #expect(outcome.result == .connected)
        return outcome
    }

    @Test func theServersTextArrivesWithMacLineEndings() async throws {
        let seen = try await watch(sharing: true, seconds: 10, untilReceived: true)
        #expect(seen.received == Self.serverText)
        #expect(seen.clipboardConnected)
    }

    @Test func textFromTheMacReachesTheServerWithWindowsLineEndings() async throws {
        let before = Self.textsTheServerReceived().count
        var configuration = TestHost.configuration
        configuration.sharesClipboard = true
        let session = RDPSession(configuration: configuration, delegate: TestHost.delegate())
        session.start()
        var states = session.states.makeAsyncIterator()
        while let state = await states.next() {
            if case .connected = state { break }
        }
        session.send([.clipboardText("Héllo, Welt ✓\nzweite Zeile")])
        // Waiting sleeps instead of blocking a thread other tests need (#213).
        var received: [String] = []
        let deadline = Date().addingTimeInterval(10)
        while received.isEmpty, Date() < deadline {
            try await Task.sleep(for: .milliseconds(50))
            received = Array(Self.textsTheServerReceived().dropFirst(before))
        }
        session.disconnect()
        while await states.next() != nil {}
        #expect(received == ["Héllo, Welt ✓\r\nzweite Zeile"])
    }

    @Test func withSharingOffNothingPassesEitherWay() async throws {
        let before = Self.textsTheServerReceived().count
        let seen = try await watch(
            sharing: false, offering: "must not leave the Mac", seconds: 3, untilReceived: false
        )
        #expect(!seen.clipboardConnected)
        #expect(seen.bytesSent == 0)
        #expect(seen.received == nil)
        #expect(Self.textsTheServerReceived().count == before)
    }
}
