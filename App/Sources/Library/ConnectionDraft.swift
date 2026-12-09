import Foundation
import VistaraCore

/// A connection being edited, as the editor's fields hold it, with what is
/// wrong with it in words that say how to fix it.
struct ConnectionDraft: Equatable {
    var name = ""
    var host = ""
    var port = String(Connection.defaultPort)
    var username = ""
    var domain = ""
    var folderID: UUID?
    var tags: [String] = []

    /// The desktop, or one program (docs/DESIGN.md, RemoteApp). The program
    /// is kept while The Desktop is chosen.
    var opens = Connection.Program.Opens.desktop
    var programPath = ""
    var programArguments = ""

    var resolutionMode = Connection.ResolutionMode.matchWindow
    var fixedWidth = "1920"
    var fixedHeight = "1080"
    var usesHiDPI = true
    var usesAllDisplays = false

    var sharesClipboard = true
    /// Kept while Share clipboard is off, but only used with it.
    var copiesFiles = false
    var printsOnThisMac = true
    var usesSmartCards = false
    var audioMode = Connection.AudioMode.playOnThisMac
    /// The only folders the remote computer sees.
    var sharedFolders: [Connection.SharedFolder] = []

    var reconnectsAutomatically = true
    var requiresNLA = true
    var certificatePolicy = Connection.CertificatePolicy.askOnFirstUse

    /// The gateway, as the Gateway section's fields hold it: the address with
    /// a port after a colon when it is not 443.
    var gatewayUsage = Connection.Gateway.Usage.never
    var gatewayAddress = ""
    var gatewaySignIn = Connection.Gateway.SignIn.sameAsComputer
    var gatewayUsername = ""
    var gatewayDomain = ""

    /// The connection being edited, which keeps everything the editor does
    /// not show. A new connection when nil.
    private var original: Connection?

    init() {}

    init(_ connection: Connection) {
        original = connection
        name = connection.name
        host = connection.host
        port = String(connection.port)
        username = connection.username
        domain = connection.domain
        folderID = connection.folderID
        tags = connection.tags
        opens = connection.program.opens
        programPath = connection.program.path
        programArguments = connection.program.arguments
        resolutionMode = connection.resolutionMode
        fixedWidth = String(connection.fixedWidth)
        fixedHeight = String(connection.fixedHeight)
        usesHiDPI = connection.usesHiDPI
        usesAllDisplays = connection.usesAllDisplays
        sharesClipboard = connection.sharesClipboard
        copiesFiles = connection.copiesFiles
        printsOnThisMac = connection.printsOnThisMac
        usesSmartCards = connection.usesSmartCards
        audioMode = connection.audioMode
        sharedFolders = connection.sharedFolders
        reconnectsAutomatically = connection.reconnectsAutomatically
        requiresNLA = connection.requiresNLA
        certificatePolicy = connection.certificatePolicy
        let gateway = connection.gateway
        gatewayUsage = gateway.usage
        gatewayAddress = gateway.host.isEmpty ? "" : gateway.address
        gatewaySignIn = gateway.signIn
        gatewayUsername = gateway.username
        gatewayDomain = gateway.domain
    }

    var isNew: Bool { original == nil }

    // MARK: Shared folders

    /// Adds folders, skipping any already shared.
    mutating func share(_ folders: [Connection.SharedFolder]) {
        for folder in folders where !sharedFolders.contains(where: { $0.path == folder.path }) {
            sharedFolders.append(folder)
        }
    }

    mutating func stopSharing(_ path: String) {
        sharedFolders.removeAll { $0.path == path }
    }

    // MARK: Validation

    /// The host as typed, without spaces around it, and an IPv6 address
    /// without the brackets it is often written in: "[fe80::1]" is fe80::1.
    var trimmedHost: String {
        let host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard host.count > 2, host.hasPrefix("["), host.hasSuffix("]") else { return host }
        return String(host.dropFirst().dropLast())
    }

    /// Why the host can't be used, or nil.
    var hostProblem: String? {
        let host = trimmedHost
        if host.isEmpty { return "Enter the computer’s name or address." }
        if host.contains("://") || host.contains("/") {
            return "Enter only the computer’s name, without “rdp://” or a path."
        }
        if host.contains(where: \.isWhitespace) { return "A computer’s name can’t contain spaces." }
        // One colon followed by digits, or "[address]:port": a port typed
        // into the wrong field.
        let parts = host.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 2, !parts[1].isEmpty, parts[1].allSatisfy(\.isNumber) {
            return "Enter the port in the Port field."
        }
        if host.hasPrefix("["), let close = host.firstIndex(of: "]"), host[close...].hasPrefix("]:") {
            return "Enter the port in the Port field."
        }
        if host.contains("[") || host.contains("]") {
            return "Enter the address without brackets."
        }
        return nil
    }

    /// The folder to show as chosen: the connection's, or none when it names
    /// a folder that isn't among `folders`. That can be one this Mac hasn't
    /// received yet, so `folderID` keeps it unless another folder is picked.
    func shownFolderID(among folders: [Folder]) -> UUID? {
        folders.contains { $0.id == folderID } ? folderID : nil
    }

    var portValue: Int? {
        guard let value = Int(port.trimmingCharacters(in: .whitespaces)), Connection.ports.contains(value) else {
            return nil
        }
        return value
    }

    var portProblem: String? {
        portValue == nil ? "Enter a port from 1 to 65535." : nil
    }

    var opensProgram: Bool { opens == .program }

    var programProblem: String? {
        guard opensProgram, programPath.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return "Enter the program as the computer publishes it, such as ||WINWORD."
    }

    var sizeProblem: String? {
        // A program's windows have their own sizes.
        guard resolutionMode == .fixed, !opensProgram else { return nil }
        let width = Int(fixedWidth.trimmingCharacters(in: .whitespaces))
        let height = Int(fixedHeight.trimmingCharacters(in: .whitespaces))
        guard let width, let height, Connection.sides.contains(width), Connection.sides.contains(height) else {
            return "Enter a width and height from 200 to 8192."
        }
        return nil
    }

    var isValid: Bool {
        hostProblem == nil && portProblem == nil && sizeProblem == nil && gatewayProblem == nil && programProblem == nil
    }

    /// One line under a choice that makes the connection less safe.
    /// Said beneath Use smart cards while NLA is required (docs/DESIGN.md,
    /// Smart cards): signing in with a card through NLA needs Kerberos,
    /// which Vistara does not carry.
    var smartCardNote: String? {
        usesSmartCards && requiresNLA
            ? "Cards work in the session. To sign in to the computer with a card, "
                + "turn off Network Level Authentication."
            : nil
    }

    var nlaWarning: String? {
        requiresNLA ? nil : "The computer will show its sign-in screen to anyone before checking who they are."
    }

    /// Tags without blanks and without repeats that differ only in case,
    /// in the order typed.
    static func normalizedTags(_ tags: [String]) -> [String] {
        var seen = Set<String>()
        return tags.compactMap { tag in
            let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return nil }
            return trimmed
        }
    }

    // MARK: Result

    /// The connection to save, or nil while something is invalid.
    func connection() -> Connection? {
        guard isValid, let port = portValue else { return nil }
        var connection = original ?? Connection(name: "", host: "")
        let host = trimmedHost
        let name = self.name.trimmingCharacters(in: .whitespacesAndNewlines)
        connection.name = name.isEmpty ? host : name
        connection.host = host
        connection.port = port
        let user = StoredCredentials.split(account: username.trimmingCharacters(in: .whitespacesAndNewlines))
        let typedDomain = domain.trimmingCharacters(in: .whitespaces)
        connection.username = user.username
        connection.domain = typedDomain.isEmpty ? user.domain ?? "" : typedDomain
        connection.folderID = folderID
        connection.tags = Self.normalizedTags(tags)
        connection.program = Connection.Program(
            opens: opens, path: programPath.trimmingCharacters(in: .whitespaces),
            arguments: programArguments.trimmingCharacters(in: .whitespaces)
        )
        connection.resolutionMode = resolutionMode
        if resolutionMode == .fixed, let width = Int(fixedWidth), let height = Int(fixedHeight) {
            connection.fixedWidth = width
            connection.fixedHeight = height
        }
        connection.usesHiDPI = usesHiDPI
        connection.usesAllDisplays = usesAllDisplays
        connection.sharesClipboard = sharesClipboard
        connection.copiesFiles = copiesFiles
        connection.printsOnThisMac = printsOnThisMac
        connection.usesSmartCards = usesSmartCards
        connection.audioMode = audioMode
        connection.sharedFolders = sharedFolders
        connection.reconnectsAutomatically = reconnectsAutomatically
        connection.requiresNLA = requiresNLA
        connection.certificatePolicy = certificatePolicy
        connection.gateway = gateway
        return connection
    }
}
