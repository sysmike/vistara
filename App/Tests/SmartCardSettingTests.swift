import Foundation
import Testing
import VistaraCore
@testable import Vistara

/// The connection's smart card choice, on its way from the library to the
/// session (docs/DESIGN.md, Smart cards).
@Suite
@MainActor
struct SmartCardSettingTests {
    @Test
    func smartCardsAreOffUnlessTurnedOn() throws {
        #expect(!Connection(name: "PC", host: "pc").usesSmartCards)
        #expect(!NewConnectionDefaults().usesSmartCards)
        #expect(!ConnectionDraft().usesSmartCards)
        let saved = Data(#"{"sharesClipboard":true}"#.utf8)
        #expect(try !JSONDecoder().decode(NewConnectionDefaults.self, from: saved).usesSmartCards)
        let older = Data(#"{"id":"6F1D2B44-8D4A-4C8E-9A57-3E1F5B0C7D21","name":"PC","host":"pc"}"#.utf8)
        #expect(try !JSONDecoder().decode(Connection.self, from: older).usesSmartCards)
    }

    @Test
    func theChoiceReachesTheSession() throws {
        var defaults = NewConnectionDefaults()
        defaults.usesSmartCards = true
        #expect(ConnectionDraft(defaults: defaults).usesSmartCards)
        let reloaded = try JSONDecoder().decode(NewConnectionDefaults.self, from: JSONEncoder().encode(defaults))
        #expect(reloaded.usesSmartCards)

        var connection = Connection(name: "PC", host: "pc")
        connection.usesSmartCards = true
        #expect(SessionTarget(connection: connection).usesSmartCards)
        #expect(ConnectionDraft(connection).connection()?.usesSmartCards == true)
        #expect(!SessionTarget(connection: Connection(name: "PC", host: "pc")).usesSmartCards)
    }
}
