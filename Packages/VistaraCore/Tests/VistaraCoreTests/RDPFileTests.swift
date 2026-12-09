import Foundation
import Testing

@testable import VistaraCore

/// Modelled on a file saved by the Microsoft client, shortened.
private let sampleText = """
    screen mode id:i:2
    use multimon:i:0
    desktopwidth:i:1920
    desktopheight:i:1080
    session bpp:i:32
    full address:s:build01.example.com:3390
    audiomode:i:2
    redirectclipboard:i:0
    autoreconnection enabled:i:1
    authentication level:i:2
    enablecredsspsupport:i:1
    username:s:EXAMPLE\\alice
    drivestoredirect:s:C:\\;D:\\
    password 51:b:01000000D08C9DDF0115D1118C7A00C04FC297EB
    """

@Test func parsesKeyTypeValueLines() {
    let file = RDPFile(text: sampleText)
    #expect(file.settings.count == 13)
    #expect(file.skippedLines.isEmpty)
    #expect(file.integer("desktopwidth") == 1920)
    #expect(file.string("full address") == "build01.example.com:3390")
    #expect(file.string("drivestoredirect") == "C:\\;D:\\")
}

@Test func keysAreCaseInsensitive() {
    let file = RDPFile(text: "Full Address:S:host\nDesktopWidth:I:800")
    #expect(file.string("full address") == "host")
    #expect(file.integer("DESKTOPWIDTH") == 800)
}

@Test func malformedLinesAreSkippedAndReported() {
    let file = RDPFile(text: "full address:s:host\nnot a setting\ndesktopwidth:i:wide\nkey:x:1\n:s:empty key\n\n")
    #expect(file.settings == [.init(key: "full address", value: .string("host"))])
    #expect(file.skippedLines == ["not a setting", "desktopwidth:i:wide", "key:x:1", ":s:empty key"])
}

@Test func passwordsAreDiscardedOnParse() {
    let file = RDPFile(text: sampleText + "\ngatewaypassword:s:hunter2")
    #expect(file.droppedPassword)
    #expect(!file.settings.contains { $0.key.contains("password") })
    #expect(!file.text.contains("hunter2"))
    #expect(!file.text.contains("01000000D08C"))
}

@Test func filesWithoutAPasswordDoNotReportOne() {
    #expect(!RDPFile(text: "full address:s:host").droppedPassword)
}

@Test func readsUTF16WithByteOrderMarkAndWindowsLineEndings() throws {
    let text = "full address:s:höst.example.com\r\ndesktopwidth:i:1280\r\n"
    var littleEndian = Data([0xFF, 0xFE])
    littleEndian.append(try #require(text.data(using: .utf16LittleEndian)))
    var bigEndian = Data([0xFE, 0xFF])
    bigEndian.append(try #require(text.data(using: .utf16BigEndian)))

    for data in [littleEndian, bigEndian] {
        let file = try RDPFile(data: data)
        #expect(file.string("full address") == "höst.example.com")
        #expect(file.integer("desktopwidth") == 1280)
    }
}

@Test func readsUTF8WithAndWithoutByteOrderMark() throws {
    let text = "full address:s:höst.example.com\n"
    let plain = Data(text.utf8)
    #expect(try RDPFile(data: plain).string("full address") == "höst.example.com")
    #expect(try RDPFile(data: Data([0xEF, 0xBB, 0xBF]) + plain).string("full address") == "höst.example.com")
}

@Test func writtenDataReadsBack() throws {
    let file = RDPFile(text: sampleText)
    let data = file.data
    #expect(data.prefix(2) == Data([0xFF, 0xFE]))
    #expect(try RDPFile(data: data).settings == file.settings)
}

@Test func importMapsKnownSettings() throws {
    let connection = try RDPFileMapping.connection(from: RDPFile(text: sampleText), name: "Build Server")
    #expect(connection.name == "Build Server")
    #expect(connection.host == "build01.example.com")
    #expect(connection.port == 3390)
    #expect(connection.username == "alice")
    #expect(connection.domain == "EXAMPLE")
    #expect(connection.resolutionMode == .fixed)
    #expect(connection.fixedWidth == 1920)
    #expect(connection.fixedHeight == 1080)
    #expect(connection.audioMode == .off)
    #expect(!connection.sharesClipboard)
    #expect(connection.reconnectsAutomatically)
    #expect(connection.requiresNLA)
    #expect(connection.certificatePolicy == .askOnFirstUse)
    #expect(!connection.usesAllDisplays)
    #expect(connection.additionalRDPSettings == [
        "screen mode id:i:2", "session bpp:i:32", "drivestoredirect:s:C:\\;D:\\"
    ])
}

@Test func importNeverTurnsCertificateChecksOff() throws {
    for level in [0, 2, 3] {
        let file = RDPFile(text: "full address:s:host\nauthentication level:i:\(level)")
        #expect(try RDPFileMapping.connection(from: file, name: "A").certificatePolicy == .askOnFirstUse)
    }
    let strict = RDPFile(text: "full address:s:host\nauthentication level:i:1")
    #expect(try RDPFileMapping.connection(from: strict, name: "A").certificatePolicy == .requireTrusted)
}

@Test func importWithoutAnAddressFails() {
    #expect(throws: RDPFileMapping.ImportError.missingAddress) {
        try RDPFileMapping.connection(from: RDPFile(text: "desktopwidth:i:800"), name: "A")
    }
}

@Test func addressesSplitIntoHostAndPort() {
    let expectations: [String: String] = [
        "host": "host|nil",
        "host:3390": "host|3390",
        "[fe80::1]:3390": "fe80::1|3390",
        "[fe80::1]": "fe80::1|nil",
        "fe80::1": "fe80::1|nil"
    ]
    for (address, expected) in expectations {
        let result = RDPFileMapping.splitAddress(address)
        #expect("\(result.host)|\(result.port.map(String.init) ?? "nil")" == expected)
    }
    #expect(RDPFileMapping.joinAddress(host: "host", port: 3389) == "host")
    #expect(RDPFileMapping.joinAddress(host: "host", port: 3390) == "host:3390")
    #expect(RDPFileMapping.joinAddress(host: "fe80::1", port: 3390) == "[fe80::1]:3390")
}

/// What the editor would refuse is ignored, as if the file named nothing:
/// a session would otherwise use another port or size than the file says.
@Test func portsAndSizesOutOfRangeAreIgnored() throws {
    func imported(_ text: String) throws -> Connection {
        try RDPFileMapping.connection(from: RDPFile(text: text), name: "Test")
    }
    #expect(try imported("full address:s:host:70000").port == Connection.defaultPort)
    #expect(try imported("full address:s:host:70000").host == "host")
    #expect(try imported("full address:s:host:0").port == Connection.defaultPort)
    #expect(try imported("full address:s:[fe80::1]:99999").port == Connection.defaultPort)
    #expect(try imported("full address:s:host\nserver port:i:-1").port == Connection.defaultPort)
    #expect(try imported("full address:s:host\nserver port:i:3390").port == 3390)
    #expect(try imported("full address:s:host:65535").port == 65535)

    let tiny = try imported("full address:s:host\ndesktopwidth:i:5\ndesktopheight:i:5")
    #expect(tiny.resolutionMode == Connection(name: "", host: "").resolutionMode)
    let huge = try imported("full address:s:host\ndesktopwidth:i:100000\ndesktopheight:i:1080")
    #expect(huge.resolutionMode == Connection(name: "", host: "").resolutionMode)
    let fixed = try imported("full address:s:host\ndesktopwidth:i:1280\ndesktopheight:i:720")
    #expect(fixed.resolutionMode == .fixed && fixed.fixedWidth == 1280 && fixed.fixedHeight == 720)

    let gateway = try imported("full address:s:host\ngatewayhostname:s:gw.example.com:99999")
    #expect(gateway.gateway.host == "gw.example.com")
    #expect(gateway.gateway.port == Connection.Gateway.defaultPort)
}

@Test func exportThenImportGivesTheSameConnection() throws {
    var connection = Connection(name: "Lab", host: "fe80::1")
    connection.port = 3390
    connection.username = "bob"
    connection.domain = "LAB"
    connection.resolutionMode = .scaleToFit
    connection.usesHiDPI = false
    connection.sharesClipboard = false
    connection.printsOnThisMac = false
    connection.audioMode = .playOnRemote
    connection.reconnectsAutomatically = false
    connection.requiresNLA = false
    connection.certificatePolicy = .requireTrusted
    connection.usesAllDisplays = true
    connection.additionalRDPSettings = ["session bpp:i:32"]

    let file = try RDPFile(data: RDPFileMapping.file(from: connection).data)
    var imported = try RDPFileMapping.connection(from: file, name: "Lab")
    imported.id = connection.id
    #expect(imported == connection)
}

/// A key the export writes but `mappedKeys` lacks would be written twice
/// once a file is read back and saved, and kept as an extra setting on import.
@Test func everyExportedKeyIsAMappedKey() {
    var connection = Connection(name: "Everything", host: "host.example.com")
    connection.username = "kim"
    connection.domain = "CORP"
    connection.resolutionMode = .fixed
    connection.gateway = .init(
        usage: .always, host: "gw.example.com", port: 8443, signIn: .anotherAccount, username: "kim", domain: "CORP"
    )
    connection.program = .init(opens: .program, path: "||WINWORD", arguments: "/safe")

    let keys = RDPFileMapping.file(from: connection).settings.map(\.key)
    #expect(Set(keys).subtracting(RDPFileMapping.mappedKeys).isEmpty, "\(keys)")
    #expect(Set(keys).count == keys.count, "a key is written twice: \(keys)")
}

@Test func exportNeverContainsAPassword() {
    var connection = Connection(name: "A", host: "host")
    connection.additionalRDPSettings = ["password 51:b:DEADBEEF", "gatewaypassword:s:hunter2", "session bpp:i:32"]

    let file = RDPFileMapping.file(from: connection)
    #expect(!file.text.lowercased().contains("password"))
    #expect(!file.text.contains("hunter2"))
    #expect(file.integer("session bpp") == 32)
}

/// All Displays is the Microsoft client's "use multimon" (#113).
@Test func allDisplaysIsUseMultimon() throws {
    let file = RDPFile(text: "full address:s:host\nuse multimon:i:1\nselectedmonitors:s:0,1")
    let connection = try RDPFileMapping.connection(from: file, name: "A")
    #expect(connection.usesAllDisplays)
    // Which displays is not Vistara's to choose yet; the line is kept.
    #expect(connection.additionalRDPSettings == ["selectedmonitors:s:0,1"])
    #expect(RDPFileMapping.file(from: connection).integer("use multimon") == 1)
    var single = connection
    single.usesAllDisplays = false
    #expect(RDPFileMapping.file(from: single).integer("use multimon") == 0)
}

@Test func copyingFilesIsNeitherImportedNorExported() throws {
    // .rdp files have no setting for it: imports leave it off, exports write nothing for it.
    let imported = try RDPFileMapping.connection(from: RDPFile(text: sampleText), name: "Build Server")
    #expect(!imported.copiesFiles)

    var connection = Connection(name: "Lab", host: "lab")
    let without = RDPFileMapping.file(from: connection).text
    connection.copiesFiles = true
    #expect(RDPFileMapping.file(from: connection).text == without)
}

@Test func printingIsImportedAndExported() throws {
    // Without the key, as in the sample, printing stays on.
    let sample = try RDPFileMapping.connection(from: RDPFile(text: sampleText), name: "Build Server")
    #expect(sample.printsOnThisMac)
    let text = "full address:s:pc\nredirectprinters:i:0\n"
    let off = try RDPFileMapping.connection(from: RDPFile(text: text), name: "PC")
    #expect(!off.printsOnThisMac)
    #expect(off.additionalRDPSettings.isEmpty)

    #expect(RDPFileMapping.file(from: Connection(name: "PC", host: "pc")).text.contains("redirectprinters:i:1"))
    #expect(RDPFileMapping.file(from: off).text.contains("redirectprinters:i:0"))
}

@Test func smartCardsAreImportedAndExported() throws {
    // Without the key, as in the sample, smart cards stay off.
    let sample = try RDPFileMapping.connection(from: RDPFile(text: sampleText), name: "Build Server")
    #expect(!sample.usesSmartCards)
    let withCards = try RDPFileMapping.connection(
        from: RDPFile(text: "full address:s:pc\nredirectsmartcards:i:1\n"), name: "PC"
    )
    #expect(withCards.usesSmartCards)
    #expect(withCards.additionalRDPSettings.isEmpty)
    let withoutCards = try RDPFileMapping.connection(
        from: RDPFile(text: "full address:s:pc\nredirectsmartcards:i:0\n"), name: "PC"
    )
    #expect(!withoutCards.usesSmartCards)

    #expect(RDPFileMapping.file(from: Connection(name: "PC", host: "pc")).integer("redirectsmartcards") == 0)
    #expect(RDPFileMapping.file(from: withCards).integer("redirectsmartcards") == 1)
    #expect(try RDPFileMapping.connection(from: RDPFileMapping.file(from: withCards), name: "PC").usesSmartCards)
}

/// What the connection list shows and what dragging a connection to another
/// app gives: an IPv6 host with a port needs brackets, or the port reads as
/// part of the address.
@Test func addressesShowThePortOnlyWhenItIsNotTheUsualOne() {
    func address(_ host: String, _ port: Int) -> String {
        var connection = Connection(name: "", host: host)
        connection.port = port
        return connection.address
    }
    #expect(address("build01.example.com", 3389) == "build01.example.com")
    #expect(address("build01.example.com", 3390) == "build01.example.com:3390")
    #expect(address("10.0.0.5", 3390) == "10.0.0.5:3390")
    #expect(address("fe80::1", 3389) == "fe80::1")
    #expect(address("fe80::1", 3390) == "[fe80::1]:3390")

    let computer = TrustedCertificate(host: "fe80::1", port: 3390, fingerprint: "", dateAdded: Date())
    #expect(computer.address == "[fe80::1]:3390")
    func gateway(_ host: String, _ port: UInt16) -> TrustedCertificate {
        TrustedCertificate(host: host, port: port, fingerprint: "", dateAdded: Date(), isGateway: true)
    }
    #expect(gateway("gw.example.com", 443).address == "gw.example.com")
    #expect(gateway("fd00::1", 8443).address == "[fd00::1]:8443")
    let computerOn443 = TrustedCertificate(host: "pc", port: 443, fingerprint: "", dateAdded: Date())
    #expect(computerOn443.address == "pc:443")
}
