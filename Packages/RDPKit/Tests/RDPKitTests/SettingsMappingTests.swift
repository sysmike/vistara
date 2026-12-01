import Foundation
import Testing

@testable import RDPKit

/// What a connection attempt hands to FreeRDP, read back from FreeRDP. No
/// server is needed: the settings are applied before connecting, and
/// connecting to a closed port fails at once.
@Suite
struct SettingsMappingTests {
    private func settings(
        _ change: (inout SessionHandle.Target) -> Void = { _ in }
    ) throws -> SessionHandle.GivenSettings {
        let handle = try #require(SessionHandle())
        var target = SessionHandle.Target(host: "127.0.0.1", port: 1, username: "nobody", domain: nil, password: "")
        change(&target)
        _ = handle.connect(to: target)
        return handle.settingsGiven
    }

    @Test func byDefaultOnlyNetworkLevelAuthenticationIsOffered() throws {
        let given = try settings()
        #expect(given.nla)
        #expect(!given.tls)
        #expect(!given.rdp)
    }

    @Test func notRequiringNLAAlsoAllowsTLSButNeverLegacySecurity() throws {
        let given = try settings { $0.requiresNLA = false }
        #expect(given.nla)
        #expect(given.tls)
        #expect(!given.rdp)
    }

    @Test func tlsIsAlwaysVersion1Point2OrNewerAt112Bits() throws {
        for requiresNLA in [true, false] {
            let given = try settings { $0.requiresNLA = requiresNLA }
            #expect(given.tlsMinimumVersion == 0x0303)
            #expect(given.tlsSecurityLevel == 2)
        }
    }

    @Test func eachSoundChoiceTellsTheServerWhereSoundGoes() throws {
        // Remote console audio: played there. Audio playback: sent here.
        let expected: [RDPAudioMode: (remote: Bool, here: Bool)] = [
            .thisMac: (false, true), .remote: (true, false), .off: (false, false)
        ]
        for (mode, flags) in expected {
            let given = try settings { $0.audio = mode }
            #expect(given.remoteConsoleAudio == flags.remote, "\(mode)")
            #expect(given.audioPlayback == flags.here, "\(mode)")
        }
    }

    @Test func theKeyboardIsAnnouncedOnlyWhenKnown() throws {
        // FreeRDP's own defaults: no layout, IBM enhanced keyboard (type 4).
        let unknown = try settings()
        #expect(unknown.keyboardLayout == 0)
        #expect(unknown.keyboardType == 4)

        let german = try settings { $0.keyboard = RDPKeyboard(layout: 0x0407) }
        #expect(german.keyboardLayout == 0x0407)
        #expect(german.keyboardType == 4)

        let japanese = try settings { $0.keyboard = RDPKeyboard(layout: 0x0411, type: 7, subtype: 2, functionKeys: 12) }
        #expect(japanese.keyboardLayout == 0x0411)
        #expect(japanese.keyboardType == 7)
    }

    @Test func theDesktopScaleIsPassedOn() throws {
        try #expect(settings { $0.scalePercent = 200 }.desktopScaleFactor == 200)
    }

    @Test func smartCardsAreOfferedOnlyWhenAsked() throws {
        let without = try settings()
        #expect(!without.redirectsSmartCards)
        #expect(!without.deviceRedirection)

        let with = try settings { $0.usesSmartCards = true }
        #expect(with.redirectsSmartCards)
        #expect(with.deviceRedirection)
        #expect(!with.emulatesSmartCard)

        // The emulated card is for tests and needs the choice too.
        let card = SessionHandle.EmulatedSmartCard(certificate: "certificate", privateKey: "key")
        try #expect(!settings { $0.emulatedSmartCard = card }.emulatesSmartCard)
        let emulated = try settings {
            $0.usesSmartCards = true
            $0.emulatedSmartCard = card
        }
        #expect(emulated.emulatesSmartCard)
    }
}
