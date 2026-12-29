import AppKit
import SwiftUI
import Testing
import VistaraCore
@testable import Vistara

/// Renaming a folder in the sidebar as the user does: typing over the name,
/// then Return to keep the new one or Escape to leave it as it was.
@Suite(.serialized)
@MainActor
struct FolderRenameTests {
    /// A folder named "Lab" being renamed in a sidebar, "Renamed" typed over
    /// its name, then `press` on the window. The model once the field is gone.
    private func renaming(_ press: (NSWindow) -> Void) async throws -> LibraryModel {
        let (model, _) = try await temporaryLibrary()
        let folder = try #require(model.addFolder())
        model.renameFolder(folder, to: "Lab")
        model.renamingFolderID = folder

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 260, height: 400), styleMask: [.titled, .closable],
            backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: LibrarySidebar(model: model))
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }

        await waitUntil("the folder's name is being edited") { window.firstResponder is NSTextView }
        // SwiftUI learns of the focus a few milliseconds later, and Escape
        // does not reach the field before that (#226).
        try await Task.sleep(for: .milliseconds(200))
        let editor = try #require(window.firstResponder as? NSTextView)
        editor.selectAll(nil)
        editor.insertText("Renamed", replacementRange: editor.selectedRange())
        press(window)
        await waitUntil("the name field is gone") { model.renamingFolderID == nil }
        // Whatever the field does as it goes away, as it loses focus.
        try await Task.sleep(for: .milliseconds(500))
        return model
    }

    /// A key pressed and released in the window.
    private static func press(_ characters: String, keyCode: UInt16, in window: NSWindow) {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
            ) else { continue }
            window.sendEvent(event)
        }
    }

    @Test
    func returnKeepsTheNewName() async throws {
        let model = try await renaming { Self.press("\r", keyCode: 36, in: $0) }
        #expect(model.library.folders.map(\.name) == ["Renamed"])
    }

    @Test
    func escapeLeavesTheNameAsItWas() async throws {
        let model = try await renaming { Self.press("\u{1b}", keyCode: 53, in: $0) }
        #expect(model.library.folders.map(\.name) == ["Lab"])
    }
}
