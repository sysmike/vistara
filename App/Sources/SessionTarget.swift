import Foundation
import RDPKit
import RDPKitUI
import VistaraCore

/// The computer a session window connects to.
struct SessionTarget: Equatable, Sendable {
    /// Shown as the window title.
    var name: String
    var host: String
    var port: UInt16
    /// Suggested in the credentials sheet when nothing is saved.
    var username = ""
    var domain: String?

    /// How the remote desktop gets its size: from the saved connection, or
    /// following the window at full Retina resolution.
    var resolutionMode = Connection.ResolutionMode.matchWindow
    var fixedWidth = 1920
    var fixedHeight = 1080
    var usesHiDPI = true

    /// Security and device options from the saved connection.
    var requiresNLA = true
    var certificatePolicy = Connection.CertificatePolicy.askOnFirstUse
    var audioMode = Connection.AudioMode.playOnThisMac
    var sharesClipboard = true
    /// Files through the clipboard too; only with `sharesClipboard`.
    var copiesFiles = false
    /// The remote computer gets the printer "Vistara" (docs/DESIGN.md, Printing).
    var printsOnThisMac = true
    /// The remote computer can use the Mac's smart cards (docs/DESIGN.md,
    /// Smart cards).
    var usesSmartCards = false
    var reconnectsAutomatically = true
    /// Opened for each session by SharedFolderAccess.
    var sharedFolders: [Connection.SharedFolder] = []
    /// One desktop across all of the Mac's displays, in full screen
    /// (docs/DESIGN.md, Multiple displays).
    var usesAllDisplays = false
    /// The gateway to go through, when the connection uses one.
    var gateway: Connection.Gateway?
    /// The program to open in place of the desktop, when the connection opens
    /// one (docs/DESIGN.md, RemoteApp). Its windows are Mac windows of their own.
    var program: Connection.Program?

    /// What RDPKit is told about this target, for a desktop of the given size.
    func configuration(desktop: DesktopSize) -> RDPSessionConfiguration {
        let audio: RDPAudioMode = switch audioMode {
        case .playOnThisMac: .thisMac
        case .playOnRemote: .remote
        case .off: .off
        }
        var configuration = RDPSessionConfiguration(
            host: host,
            port: port,
            username: username,
            domain: domain,
            desktopWidth: UInt32(desktop.width),
            desktopHeight: UInt32(desktop.height),
            scalePercent: UInt32(desktop.scalePercent),
            requiresNLA: requiresNLA,
            audio: audio,
            sharesClipboard: sharesClipboard,
            copiesFiles: sharesClipboard && copiesFiles,
            reconnectsAutomatically: reconnectsAutomatically
        )
        configuration.gateway = gateway.map(Self.rdpGateway)
        configuration.program = program.map { RDPProgram(path: $0.path, arguments: $0.arguments) }
        configuration.usesSmartCards = usesSmartCards
        return configuration
    }

    /// The gateway as RDPKit takes it. The gateway's own account is asked for
    /// when connecting, by its own sheet (#124).
    private static func rdpGateway(_ gateway: Connection.Gateway) -> RDPGateway {
        let signIn: RDPGateway.SignIn = switch gateway.signIn {
        case .sameAsComputer: .sameAsComputer
        case .anotherAccount:
            .ownAccount(username: gateway.username, domain: gateway.domain.isEmpty ? nil : gateway.domain)
        }
        return RDPGateway(host: gateway.host, port: UInt16(clamping: gateway.port), signIn: signIn)
    }

    /// The saved connection this target comes from, if any.
    var connectionID: UUID?

    /// Whether a program of `other` runs in this target's session: the same
    /// computer, user, and gateway (docs/DESIGN.md, RemoteApp).
    func sharesSession(with other: SessionTarget) -> Bool {
        host.lowercased() == other.host.lowercased() && port == other.port
            && username.lowercased() == other.username.lowercased()
            && (domain ?? "").lowercased() == (other.domain ?? "").lowercased()
            && gateway?.host.lowercased() == other.gateway?.host.lowercased() && gateway?.port == other.gateway?.port
    }

    /// Identifies this target's item in the credential store: the saved
    /// connection's identifier, or else the computer's address.
    var credentialKey: String {
        connectionID?.uuidString ?? "\(host.lowercased()):\(port)"
    }
}

/// What the credentials sheet starts with. Never a password.
struct CredentialsRequest: Equatable {
    var username: String
    var domain: String
    var remember: Bool
    /// Why the sheet is back, after credentials were refused.
    var message: String?
}

/// What the user entered in the credentials sheet.
struct CredentialsAnswer {
    var username: String
    var domain: String
    var password: String
    var remember: Bool

    var domainOrNil: String? {
        domain.isEmpty ? nil : domain
    }
}

/// What the user decided about a certificate.
enum CertificateDecision {
    case cancel
    /// Continue this time and ask again next time.
    case trustOnce
    /// Continue, and remember the certificate for this computer.
    case alwaysTrust
}

extension SessionTarget {
    /// What a session window needs from a saved connection.
    init(connection: Connection) {
        self.init(
            name: connection.name.isEmpty ? connection.host : connection.name,
            host: connection.host,
            port: UInt16(clamping: connection.port),
            username: connection.username,
            domain: connection.domain.isEmpty ? nil : connection.domain
        )
        connectionID = connection.id
        resolutionMode = connection.resolutionMode
        fixedWidth = connection.fixedWidth
        fixedHeight = connection.fixedHeight
        usesHiDPI = connection.usesHiDPI
        usesAllDisplays = connection.usesAllDisplays
        gateway = connection.gateway.isUsed ? connection.gateway : nil
        program = connection.program.isUsed ? connection.program : nil
        requiresNLA = connection.requiresNLA
        certificatePolicy = connection.certificatePolicy
        audioMode = connection.audioMode
        sharesClipboard = connection.sharesClipboard
        copiesFiles = connection.copiesFiles
        printsOnThisMac = connection.printsOnThisMac
        usesSmartCards = connection.usesSmartCards
        reconnectsAutomatically = connection.reconnectsAutomatically
        sharedFolders = connection.sharedFolders
    }
}
