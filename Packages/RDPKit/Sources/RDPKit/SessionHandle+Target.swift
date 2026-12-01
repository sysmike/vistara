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

/// The emulated card's certificate and key as the C interface takes them,
/// valid while this lives. The key is erased when it goes.
final class EmulatedCardStrings {
    private let certificate: UnsafeMutablePointer<CChar>?
    private let key: UnsafeMutablePointer<CChar>?

    init(_ card: SessionHandle.EmulatedSmartCard?) {
        certificate = card.flatMap { strdup($0.certificate) }
        key = card.flatMap { strdup($0.privateKey) }
    }

    func apply(to options: inout vistara_connect_options) {
        options.emulated_card_certificate = certificate.map { UnsafePointer($0) }
        options.emulated_card_key = key.map { UnsafePointer($0) }
    }

    deinit {
        free(certificate)
        if let key {
            let length = strlen(key)
            memset_s(key, length, 0, length)
            free(key)
        }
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
