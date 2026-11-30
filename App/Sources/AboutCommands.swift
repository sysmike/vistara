import AppKit
import SwiftUI

/// Vistara > About Vistara: the standard panel, with the licenses of Vistara
/// and of the software linked into it as credits (docs/DESIGN.md, Menu bar).
/// The text is Acknowledgements.txt, which scripts/embed-licenses.sh writes
/// into the app. The panel's own Credits.rtf or Credits.html would draw it in
/// black, unreadable in Dark Mode; this text takes the label color.
struct AboutCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Vistara") {
                var options: [NSApplication.AboutPanelOptionKey: Any] = [:]
                if let credits = Self.credits() { options[.credits] = credits }
                NSApp.orderFrontStandardAboutPanel(options: options)
            }
        }
    }

    static var acknowledgements: URL? {
        Bundle.main.url(forResource: "Acknowledgements", withExtension: "txt")
    }

    /// The acknowledgements, in a small monospaced font, since the license
    /// texts are laid out in plain text.
    static func credits(from url: URL? = acknowledgements) -> NSAttributedString? {
        guard let url, let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular),
            .foregroundColor: NSColor.labelColor
        ])
    }
}
