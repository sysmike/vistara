import AppKit
import Foundation
import RDPKitUI
import Testing
import VistaraCore
@testable import Vistara

/// The connection's smart card choice, on its way from the library to the
/// session (docs/DESIGN.md, Smart cards).
@Suite(.serialized)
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

    @Test
    func theSessionConfigurationCarriesIt() {
        let desktop = DesktopSize(width: 1024, height: 768, scalePercent: 100)
        var connection = Connection(name: "PC", host: "pc")
        #expect(!SessionTarget(connection: connection).configuration(desktop: desktop).usesSmartCards)
        connection.usesSmartCards = true
        #expect(SessionTarget(connection: connection).configuration(desktop: desktop).usesSmartCards)
    }

    /// Signing in with a card needs NLA off, which the editor says only
    /// while it matters.
    @Test
    func theEditorExplainsSigningInOnlyWithNLARequired() {
        var draft = ConnectionDraft()
        draft.requiresNLA = true
        #expect(draft.smartCardNote == nil)
        draft.usesSmartCards = true
        #expect(draft.smartCardNote?.contains("Network Level Authentication") == true)
        draft.requiresNLA = false
        #expect(draft.smartCardNote == nil)
    }

    @Test(arguments: [false, true])
    func screenshotOfTheEditorWithSmartCards(dark: Bool) async throws {
        var draft = ConnectionDraft(SampleLibrary.library.connections[0])
        draft.usesSmartCards = true
        draft.requiresNLA = true
        let view = ConnectionEditor(draft: draft, folders: []) { _ in }
        let name = dark ? "editor-smart-cards-dark" : "editor-smart-cards"
        let bytes = try await Screenshots.write(view, size: NSSize(width: 480, height: 1000), name: name, dark: dark)
        #expect(bytes > 0)
    }
}
