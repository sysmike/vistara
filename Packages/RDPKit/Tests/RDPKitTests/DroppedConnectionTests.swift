import Foundation
import Testing

@testable import RDPKit

/// In the serialized suite that resizes the test server's screen: a key on
/// its way when the server starts to resize is lost (#227).
extension IntegrationTests {
    /// The test server cuts a client's connection without a word when it
    /// presses F24, as a network that goes away would.
    private static let dropKey = RDPInputEvent.key(RDPScancode(0x76), isDown: true)

    @Test(.enabled(if: TestHost.isTestServer, "Needs the test server from scripts/run-test-server.sh"))
    func aConnectionThatDropsIsANetworkLoss() async {
        let session = RDPSession(configuration: TestHost.configuration, delegate: TestHost.delegate())
        let states = await runToEnd(session) { state, session in
            guard case .connected = state else { return }
            session.send([Self.dropKey])
        }
        guard case .disconnected(.connectionLost(let failure)) = states.last else {
            Issue.record("Expected a lost connection, got \(String(describing: states.last))")
            return
        }
        #expect(failure.kind == .networkLost)
    }
}
