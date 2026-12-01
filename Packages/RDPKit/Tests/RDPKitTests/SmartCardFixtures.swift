import CryptoKit
import Foundation

@testable import RDPKit

/// A card for FreeRDP's emulated smart card: a self-signed RSA certificate,
/// "Vistara Test Card", and its private key. Made by macOS's own openssl when
/// the tests first ask, and kept only in memory, so no key is ever checked in.
struct SmartCardFixture {
    static let commonName = "Vistara Test Card"

    let certificate: String
    let privateKey: String

    /// The card, made once per test run; nil if openssl could not make it.
    static let shared: SmartCardFixture? = try? make()

    var card: SessionHandle.EmulatedSmartCard {
        SessionHandle.EmulatedSmartCard(certificate: certificate, privateKey: privateKey)
    }

    /// The certificate's DER, from its PEM.
    var certificateDER: Data {
        let base64 = certificate.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix("-----") }.joined()
        return Data(base64Encoded: base64) ?? Data()
    }

    /// Its SHA-256 fingerprint in lowercase hexadecimal, as the test server logs it.
    var fingerprint: String {
        SHA256.hash(data: certificateDER).map { String(format: "%02x", $0) }.joined()
    }

    private static func make() throws -> SmartCardFixture {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("vistara-card-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let certificate = folder.appendingPathComponent("card.pem")
        let key = folder.appendingPathComponent("card-key.pem")
        let openssl = Process()
        openssl.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        openssl.arguments = [
            "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "30", "-subj",
            "/O=Vistara Tests/CN=\(commonName)", "-keyout", key.path, "-out", certificate.path
        ]
        openssl.standardOutput = FileHandle.nullDevice
        openssl.standardError = FileHandle.nullDevice
        try openssl.run()
        openssl.waitUntilExit()
        guard openssl.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
        return SmartCardFixture(
            certificate: try String(contentsOf: certificate, encoding: .utf8),
            privateKey: try String(contentsOf: key, encoding: .utf8)
        )
    }
}
