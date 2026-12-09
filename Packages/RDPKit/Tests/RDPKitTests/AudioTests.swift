import Foundation
import Testing

@testable import RDPKit

/// Sound from the test server, which sends a steady tone as 16-bit stereo PCM
/// at 44.1 kHz, a tenth of a second at a time.
///
/// Whether the tone is heard depends on the Mac: CI machines may have no
/// output at all. The tests check what reaches the output and say whether it
/// played.
@Suite(.serialized, .enabled(if: TestHost.isTestServer, "Needs the test server from scripts/run-test-server.sh"),
       .timeLimit(.minutes(2)))
struct AudioIntegrationTests {
    private func connect(_ audio: RDPAudioMode) async throws -> SessionHandle {
        var target = TestHost.target()
        target.audio = audio
        let (handle, result) = try #require(await connectOnOwnThread(to: target))
        #expect(result == .connected)
        return handle
    }

    /// Processes the session, on a thread of its own, until `done` holds or
    /// `seconds` have passed.
    private func run(
        _ handle: SessionHandle, seconds: TimeInterval,
        until done: @escaping @Sendable (SessionHandle) -> Bool = { _ in false }
    ) async throws {
        let handed = HandedHandle(handle: handle)
        try await onOwnThread {
            let deadline = Date().addingTimeInterval(seconds)
            while !done(handed.handle), Date() < deadline, handed.handle.poll(timeoutMilliseconds: 100) {}
        }
    }

    @Test func theRemoteComputersSoundReachesThisMacsOutput() async throws {
        let handle = try await connect(.thisMac)
        defer { handle.disconnect() }
        // One second of the tone.
        try await run(handle, seconds: 15) { $0.audioStatus.framesReceived >= 44_100 }

        let status = handle.audioStatus
        #expect(status.channelLoaded)
        #expect(status.framesReceived >= 44_100)
        #expect(status.sampleRate == 44_100)
        #expect(status.channels == 2)
        print("Sound output: \(status)")
        if status.outputRunning {
            // A running output keeps up: only the start may be cut short.
            #expect(status.framesDropped < status.framesReceived / 2)
        }
    }

    @Test(arguments: [RDPAudioMode.remote, .off])
    func soundThatDoesNotPlayHereIsNeverSentHere(_ audio: RDPAudioMode) async throws {
        let handle = try await connect(audio)
        defer { handle.disconnect() }
        try await run(handle, seconds: 3)

        let status = handle.audioStatus
        #expect(!status.channelLoaded)
        #expect(status.framesReceived == 0)
        #expect(status.outputsOpened == 0)
    }

    @Test func theSoundMovesWhenAnotherDefaultOutputIsPicked() async throws {
        let handle = try await connect(.thisMac)
        defer { handle.disconnect() }
        try await run(handle, seconds: 15) { $0.audioStatus.framesReceived > 0 }
        let before = handle.audioStatus

        SessionHandle.pretendAudioOutputChanged()
        try await run(handle, seconds: 5) { $0.audioStatus.outputChanges > before.outputChanges }
        // The sound goes on after the change.
        let changed = handle.audioStatus
        try await run(handle, seconds: 5) { $0.audioStatus.framesReceived > changed.framesReceived + 4_410 }

        let after = handle.audioStatus
        #expect(after.outputChanges == before.outputChanges + 1)
        #expect(after.framesReceived > changed.framesReceived)
        // A new output was made, unless this Mac can make none at all.
        if before.outputsOpened > 0 {
            #expect(after.outputsOpened > before.outputsOpened)
        }
    }
}
