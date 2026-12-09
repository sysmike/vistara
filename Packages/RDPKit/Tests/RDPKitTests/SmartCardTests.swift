import Foundation
import Testing

@testable import RDPKit

extension DeviceProbeSuites {
    /// Smart cards against the test server (docs/DESIGN.md, Smart cards). For
    /// each smart card device a client announces, the server lists the readers,
    /// asks whether the first has a card, and reads the certificate of FreeRDP's
    /// emulated card, which stands in for this Mac's readers here.
    @Suite(.serialized, .enabled(if: TestHost.isTestServer, "Needs the test server from scripts/run-test-server.sh"),
           .timeLimit(.minutes(2)))
    struct SmartCardIntegrationTests {
        /// The server's smart card lines after its first `before` lines, without their marker.
        static func cardLines(after before: Int) -> [String] {
            FileClipboardIntegrationTests.serverLog().dropFirst(before).compactMap { line in
                guard let marker = line.range(of: "vistara-smartcard ") else { return nil }
                return String(line[marker.upperBound...])
            }
        }

        private struct Outcome {
            var status: SessionHandle.SmartCardStatus
            var given: SessionHandle.GivenSettings
        }

        /// Connects with `target` and polls until `isDone` or `seconds` have
        /// passed, then reads what the shim counted before disconnecting.
        private func run(
            _ target: SessionHandle.Target, seconds: TimeInterval = 20, until isDone: @escaping @Sendable () -> Bool
        ) async throws -> Outcome {
            let outcome = try await onOwnThread { () -> (SessionHandle.ConnectResult, Outcome)? in
                guard let handle = SessionHandle() else { return nil }
                let result = handle.connect(to: target) { _ in true }
                defer { handle.disconnect() }
                let deadline = Date().addingTimeInterval(seconds)
                while Date() < deadline, handle.poll(timeoutMilliseconds: 100) {
                    if isDone() { break }
                }
                // Long enough for the shim to count the answer that ended the run.
                let settle = Date().addingTimeInterval(0.5)
                while Date() < settle, handle.poll(timeoutMilliseconds: 100) {
                    _ = handle.smartCardStatus
                }
                return (result, Outcome(status: handle.smartCardStatus, given: handle.settingsGiven))
            }
            let (result, seen) = try #require(outcome)
            #expect(result == .connected)
            return seen
        }

        @Test func theServerListsTheEmulatedCardAndReadsItsCertificate() async throws {
            let fixture = try #require(SmartCardFixture.shared, "openssl could not make a test card")
            let before = FileClipboardIntegrationTests.serverLog().count
            var target = TestHost.target()
            target.usesSmartCards = true
            target.emulatedSmartCard = fixture.card
            let outcome = try await run(target) { Self.cardLines(after: before).contains("done") }

            let lines = Self.cardLines(after: before)
            #expect(lines.contains("announced"))
            #expect(lines.contains("readers count=1"))
            #expect(lines.contains("card present=1"))
            #expect(lines.contains("certificate sha256=\(fixture.fingerprint)"))
            #expect(!lines.contains { $0.hasPrefix("failed") }, "\(lines)")

            #expect(outcome.given.deviceRedirection)
            #expect(outcome.given.redirectsSmartCards)
            #expect(outcome.given.emulatesSmartCard)
            #expect(outcome.status.offered)
            #expect(outcome.status.deviceLoaded)
            #expect(outcome.status.requests >= 8)
            #expect(outcome.status.readerLists >= 1)
            #expect(outcome.status.readersListed == 1)
        }

        @Test func withoutSmartCardsNoSmartCardDeviceIsAnnounced() async throws {
            // A shared folder, so the device redirection channel is there to
            // announce devices on.
            let folder = try ScratchFolder()
            defer { folder.remove() }
            let name = "VS" + UUID().uuidString.prefix(6)
            let before = FileClipboardIntegrationTests.serverLog().count
            var target = TestHost.target()
            target.sharedFolders = [RDPSharedFolder(name: name, path: folder.url.path, isReadOnly: true)]
            let outcome = try await run(target) { DriveReport(name: name).isDone }

            #expect(DriveReport(name: name).isAnnounced)
            #expect(Self.cardLines(after: before).isEmpty)
            #expect(outcome.given.deviceRedirection)
            #expect(!outcome.given.redirectsSmartCards)
            #expect(!outcome.given.emulatesSmartCard)
            #expect(outcome.status == SessionHandle.SmartCardStatus(
                offered: false, deviceLoaded: false, requests: 0, readerLists: 0, readersListed: 0
            ))
        }
    }
}
