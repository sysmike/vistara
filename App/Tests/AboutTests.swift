import AppKit
import Foundation
import Testing
@testable import Vistara

/// The licenses the app ships with (#175).
@Suite
@MainActor
struct AboutTests {
    @Test
    func theAppCarriesTheLicensesOfWhatItLinks() throws {
        let url = try #require(AboutCommands.acknowledgements)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("version 3 of the License, or (at your option)"))
        #expect(text.contains("GNU GENERAL PUBLIC LICENSE"))
        #expect(text.contains("\nFreeRDP 3."))
        #expect(text.contains("\nOpenSSL 3."))
        let apache = text.components(separatedBy: "Apache License\n").count - 1
        #expect(apache >= 2)
        #expect(text.contains("Alexander Peslyak"))
        #expect(text.contains("Redistribution and use in source and binary forms"))
    }

    @Test
    func theCreditsTakeTheLabelColor() throws {
        let credits = try #require(AboutCommands.credits())
        #expect(credits.length > 0)
        let color = credits.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        #expect(color == NSColor.labelColor)
    }
}
