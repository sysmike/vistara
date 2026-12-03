internal import CFreeRDP
import Foundation

extension SessionHandle {
    struct Target {
        var host: String
        var port: UInt16 = 3389
        var username: String
        var domain: String?
        var password: String
        var width: UInt32 = 1024
        var height: UInt32 = 768
        var scalePercent: UInt32 = 100
        var requiresNLA = true
        /// Off unless asked for, so tests that are not about sound load no
        /// sound channel.
        var audio: RDPAudioMode = .off
        var sharesClipboard = false
        var copiesFiles = false
        var printing: RDPPrinting?
        var sharedFolders: [RDPSharedFolder] = []
        /// Offers the remote computer this Mac's smart cards.
        var usesSmartCards = false
        /// For tests: FreeRDP's emulated card in place of this Mac's readers,
        /// with `usesSmartCards`. Never set by RDPSession.
        var emulatedSmartCard: EmulatedSmartCard?
        var keyboard: RDPKeyboard?
        /// Several monitors; with fewer than two, one of width x height.
        var monitors: [RDPMonitor] = []
        var gateway: Gateway?
        /// A program in place of the desktop (RemoteApp).
        var program: RDPProgram?
    }

    /// A certificate and its private key, both PEM, from which FreeRDP makes
    /// an emulated card whose PIN is the session's password. For tests.
    struct EmulatedSmartCard {
        var certificate: String
        var privateKey: String
    }

    /// The gateway to go through. Without `credentials`, it signs in with the
    /// computer's.
    struct Gateway {
        var host: String
        var port: UInt16 = 443
        var credentials: RDPCredentials?
    }
}

/// Shared folders as the C interface takes them, valid while this lives.
final class SharedFolderList {
    private var strings: [UnsafeMutablePointer<CChar>] = []
    private var folders: [vistara_shared_folder] = []
    private(set) var pointer: UnsafeMutablePointer<vistara_shared_folder>?

    init(_ shared: [RDPSharedFolder]) {
        for folder in shared {
            guard let name = strdup(folder.name) else { continue }
            guard let path = strdup(folder.path) else {
                free(name)
                continue
            }
            strings += [name, path]
            folders.append(vistara_shared_folder(name: name, path: path, read_only: folder.isReadOnly))
        }
        guard !folders.isEmpty else { return }
        pointer = .allocate(capacity: folders.count)
        pointer?.initialize(from: folders, count: folders.count)
    }

    var count: Int { folders.count }

    deinit {
        pointer?.deallocate()
        strings.forEach { free($0) }
    }
}

extension SessionHandle.Target {
    /// What a session connects to and with: its configuration and the
    /// accounts the delegate gave.
    init(_ configuration: RDPSessionConfiguration, credentials: RDPCredentials, gatewayCredentials: RDPCredentials?) {
        self.init(
            host: configuration.host,
            port: configuration.port,
            username: credentials.username,
            domain: credentials.domain,
            password: credentials.password,
            width: configuration.desktopWidth,
            height: configuration.desktopHeight,
            scalePercent: configuration.scalePercent,
            requiresNLA: configuration.requiresNLA,
            audio: configuration.audio,
            sharesClipboard: configuration.sharesClipboard,
            copiesFiles: configuration.copiesFiles,
            printing: configuration.printing,
            sharedFolders: configuration.sharedFolders,
            usesSmartCards: configuration.usesSmartCards,
            keyboard: configuration.keyboard,
            monitors: configuration.monitors,
            gateway: configuration.gateway.map {
                SessionHandle.Gateway(host: $0.host, port: $0.port, credentials: gatewayCredentials)
            },
            program: configuration.program
        )
    }
}

/// The strings a connection attempt hands to C, copied so that each stays
/// valid for the whole call. `erase()` overwrites the secrets, the passwords
/// and the emulated card's key, and frees them all.
struct ConnectStrings {
    let host: UnsafeMutablePointer<CChar>?
    let username: UnsafeMutablePointer<CChar>?
    let domain: UnsafeMutablePointer<CChar>?
    let password: UnsafeMutablePointer<CChar>?
    let gatewayHost: UnsafeMutablePointer<CChar>?
    let gatewayUsername: UnsafeMutablePointer<CChar>?
    let gatewayDomain: UnsafeMutablePointer<CChar>?
    let gatewayPassword: UnsafeMutablePointer<CChar>?
    /// The program to start in place of the desktop, if any.
    let programPath: UnsafeMutablePointer<CChar>?
    let programArguments: UnsafeMutablePointer<CChar>?
    /// Where the remote computer's print jobs go, if it prints here.
    let printFolder: UnsafeMutablePointer<CChar>?
    /// FreeRDP's emulated card, for tests.
    let cardCertificate: UnsafeMutablePointer<CChar>?
    let cardKey: UnsafeMutablePointer<CChar>?

    init(_ target: SessionHandle.Target) {
        host = strdup(target.host)
        username = strdup(target.username)
        domain = target.domain.flatMap { strdup($0) }
        password = strdup(target.password)
        gatewayHost = target.gateway.flatMap { strdup($0.host) }
        let account = target.gateway?.credentials
        gatewayUsername = account.flatMap { strdup($0.username) }
        gatewayDomain = account?.domain.flatMap { strdup($0) }
        gatewayPassword = account.flatMap { strdup($0.password) }
        programPath = target.program.flatMap { strdup($0.path) }
        programArguments = target.program.flatMap { $0.arguments.isEmpty ? nil : strdup($0.arguments) }
        printFolder = target.printing.flatMap { strdup($0.folder.path) }
        cardCertificate = target.emulatedSmartCard.flatMap { strdup($0.certificate) }
        cardKey = target.emulatedSmartCard.flatMap { strdup($0.privateKey) }
    }

    /// Points the options at the strings that need no check: the gateway's
    /// account, the program, the print folder, and the emulated card.
    func apply(to options: inout vistara_connect_options) {
        options.gateway_username = gatewayUsername.map { UnsafePointer($0) }
        options.gateway_domain = gatewayDomain.map { UnsafePointer($0) }
        options.gateway_password = gatewayPassword.map { UnsafePointer($0) }
        options.remote_app_program = programPath.map { UnsafePointer($0) }
        options.remote_app_arguments = programArguments.map { UnsafePointer($0) }
        options.print_folder = printFolder.map { UnsafePointer($0) }
        options.emulated_card_certificate = cardCertificate.map { UnsafePointer($0) }
        options.emulated_card_key = cardKey.map { UnsafePointer($0) }
    }

    func erase() {
        for secret in [password, gatewayPassword, cardKey] {
            guard let secret else { continue }
            let length = strlen(secret)
            memset_s(secret, length, 0, length)
        }
        let all = [host, username, domain, password, gatewayHost, gatewayUsername, gatewayDomain, gatewayPassword]
        for pointer in all + [programPath, programArguments, printFolder, cardCertificate, cardKey] { free(pointer) }
    }
}

extension SessionHandle.Target {
    /// The C options for these settings, pointing at the given strings. Shared
    /// folders and the certificate question are filled in by the caller.
    func options(
        host: UnsafePointer<CChar>, username: UnsafePointer<CChar>, domain: UnsafePointer<CChar>?,
        password: UnsafePointer<CChar>
    ) -> vistara_connect_options {
        vistara_connect_options(
            host: host,
            port: port,
            username: username,
            domain: domain,
            password: password,
            width: width,
            height: height,
            scale_percent: scalePercent,
            require_nla: requiresNLA,
            play_audio_on_remote: audio == .remote,
            play_audio_here: audio == .thisMac,
            share_clipboard: sharesClipboard,
            copy_files: copiesFiles,
            shared_folders: nil,
            shared_folder_count: 0,
            monitors: nil,
            monitor_count: 0,
            keyboard_layout: keyboard?.layout ?? 0,
            keyboard_type: keyboard?.type ?? 0,
            keyboard_subtype: keyboard?.subtype ?? 0,
            keyboard_function_keys: keyboard?.functionKeys ?? 0,
            decide_certificate: nil,
            decide_certificate_context: nil,
            gateway_host: nil,
            gateway_port: gateway?.port ?? 0,
            gateway_same_credentials: gateway?.credentials == nil,
            gateway_username: nil,
            gateway_domain: nil,
            gateway_password: nil,
            decide_gateway_message: nil,
            decide_gateway_message_context: nil,
            print_folder: nil,
            remote_app_program: nil,
            remote_app_arguments: nil,
            use_smart_cards: usesSmartCards,
            emulated_card_certificate: nil,
            emulated_card_key: nil
        )
    }
}
