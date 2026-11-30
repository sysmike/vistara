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

    /// The acknowledgements in the small system font. The file is wrapped
    /// for a terminal; the panel is narrower, so each paragraph's lines are
    /// joined and wrap to the panel instead.
    static func credits(from url: URL? = acknowledgements) -> NSAttributedString? {
        guard let url, let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return NSAttributedString(string: reflowed(text), attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor
        ])
    }

    /// Joins the lines of each paragraph, where blank lines part paragraphs.
    /// A heading keeps its line; the "=" under it, which lines up only in a
    /// monospaced font, goes.
    static func reflowed(_ text: String) -> String {
        var paragraphs: [[String]] = [[]]
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                if !(paragraphs.last?.isEmpty ?? true) { paragraphs.append([]) }
            } else {
                paragraphs[paragraphs.count - 1].append(trimmed)
            }
        }
        return paragraphs.filter { !$0.isEmpty }.map { lines in
            let isHeading = lines.count == 2 && lines[1].allSatisfy { $0 == "=" }
            return isHeading ? lines[0] : lines.joined(separator: " ")
        }.joined(separator: "\n\n")
    }
}
