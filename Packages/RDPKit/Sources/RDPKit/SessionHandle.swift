internal import CFreeRDP
import Foundation

/// Owns one FreeRDP instance and its context for as long as it lives.
///
/// Not thread-safe: use one handle from one thread. The exception is
/// `abortToken`, which may be used from anywhere.
final class SessionHandle {
    enum ConnectResult: Equatable {
        case connected
        case certificateRejected
        case authenticationFailed
        case cancelled
        case failed(RDPFailure)
    }

    /// Lets another thread interrupt a blocking `connect` or end `poll`.
    ///
    /// `@unchecked Sendable` because it carries the session pointer across
    /// threads. That is sound for exactly one use: `vistara_session_abort`
    /// only sets an event inside FreeRDP. The holder must drop the token
    /// before the `SessionHandle` is destroyed; `RDPSession` does so under
    /// its lock.
    struct AbortToken: @unchecked Sendable {
        fileprivate let session: OpaquePointer

        func abort() {
            vistara_session_abort(session)
        }

        /// Ends a running `poll` early. Safe from any thread, like `abort`.
        func wake() {
            vistara_session_wake(session)
        }
    }

    /// Carries the Swift closure through the C callback's context pointer.
    private final class CertificateDecider {
        let decide: (RDPCertificate) -> Bool

        init(_ decide: @escaping (RDPCertificate) -> Bool) {
            self.decide = decide
        }
    }

    /// The C callback: finds the Swift closure behind the context pointer and
    /// asks it. A certificate that cannot be read is rejected.
    private static let askDecider: vistara_certificate_decider = { context, certificate in
        guard let context, let certificate = RDPCertificate(certificate.pointee) else { return false }
        return Unmanaged<CertificateDecider>.fromOpaque(context).takeUnretainedValue().decide(certificate)
    }

    /// The shim's session. Only this type and its extensions use it.
    let session: OpaquePointer

    init?() {
        // FreeRDP's log goes through Vistara's redaction from the start.
        _ = RDPLogging.installed
        guard let session = vistara_session_create() else { return nil }
        self.session = session
    }

    deinit {
        vistara_session_destroy(session)
    }

    var abortToken: AbortToken { AbortToken(session: session) }

    /// Connects and blocks until connected or failed. `decideCertificate` is
    /// called, on this thread, for the server's certificate and the
    /// gateway's. Without it every certificate is rejected.
    /// `decideGatewayMessage` is called for what a gateway shows; without it
    /// a notice is accepted and consent declined.
    func connect(
        to target: Target, decideCertificate: ((RDPCertificate) -> Bool)? = nil,
        decideGatewayMessage: ((RDPGatewayMessage) -> Bool)? = nil
    ) -> ConnectResult {
        // strdup copies so every pointer stays valid for the whole call.
        let strings = CStrings(target)
        defer { strings.erase() }
        guard let host = strings.host, let username = strings.username, let password = strings.password else {
            return .failed(RDPFailure(kind: .cannotConnect, name: "out of memory"))
        }

        // Folders and the printer's folder, valid until connect returns.
        let printFolder = target.printing.flatMap { strdup($0.folder.path) }
        defer { free(printFolder) }
        let card = EmulatedCardStrings(target.emulatedSmartCard)
        let decider = decideCertificate.map(CertificateDecider.init)
        let messageDecider = decideGatewayMessage.map(GatewayMessageDecider.init)
        let folders = SharedFolderList(target.sharedFolders)
        var options = target.options(host: host, username: username, domain: strings.domain, password: password)
        if let decider {
            options.decide_certificate = Self.askDecider
            options.decide_certificate_context = Unmanaged.passUnretained(decider).toOpaque()
        }
        if let messageDecider {
            options.decide_gateway_message = Self.askGatewayMessageDecider
            options.decide_gateway_message_context = Unmanaged.passUnretained(messageDecider).toOpaque()
        }
        if target.gateway != nil {
            guard let gatewayHost = strings.gatewayHost else {
                return .failed(RDPFailure(kind: .cannotConnect, name: "out of memory"))
            }
            options.gateway_host = UnsafePointer(gatewayHost)
            options.gateway_username = strings.gatewayUsername.map { UnsafePointer($0) }
            options.gateway_domain = strings.gatewayDomain.map { UnsafePointer($0) }
            options.gateway_password = strings.gatewayPassword.map { UnsafePointer($0) }
        }

        // Valid while `folders` lives, which the call below ensures.
        options.shared_folders = folders.pointer.map { UnsafePointer($0) }
        options.shared_folder_count = folders.count
        options.print_folder = printFolder.map { UnsafePointer($0) }
        card.apply(to: &options)
        options.remote_app_program = strings.programPath.map { UnsafePointer($0) }
        options.remote_app_arguments = strings.programArguments.map { UnsafePointer($0) }

        let monitors = target.monitors.map(\.cMonitor)
        return withExtendedLifetime((decider, messageDecider, folders, card)) {
            monitors.withUnsafeBufferPointer { monitors in
                options.monitors = monitors.baseAddress
                options.monitor_count = monitors.count
                return switch vistara_session_connect(session, &options) {
                case VISTARA_CONNECT_OK: .connected
                case VISTARA_CONNECT_CERTIFICATE_UNTRUSTED: .certificateRejected
                case VISTARA_CONNECT_AUTHENTICATION_FAILED: .authenticationFailed
                case VISTARA_CONNECT_CANCELLED: .cancelled
                default: Self.result(for: lastFailure(whileConnected: false))
                }
            }
        }
    }

    /// FreeRDP's name for the last error, such as `FREERDP_ERROR_CONNECT_FAILED`.
    /// Settings as FreeRDP holds them, read back after `connect`.
    struct GivenSettings: Equatable {
        var nla: Bool
        var tls: Bool
        var rdp: Bool
        var tlsMinimumVersion: UInt16
        var tlsSecurityLevel: UInt32
        var remoteConsoleAudio: Bool
        var audioPlayback: Bool
        var desktopScaleFactor: UInt32
        var keyboardLayout: UInt32
        var keyboardType: UInt32
        var gateway: GivenGatewaySettings
        var deviceRedirection: Bool
        var redirectsSmartCards: Bool
        var emulatesSmartCard: Bool
    }

    /// What FreeRDP was told, read back. For tests.
    var settingsGiven: GivenSettings {
        var given = vistara_security_settings()
        vistara_session_read_settings(session, &given)
        return GivenSettings(
            nla: given.nla, tls: given.tls, rdp: given.rdp, tlsMinimumVersion: given.tls_min_version,
            tlsSecurityLevel: given.tls_security_level, remoteConsoleAudio: given.remote_console_audio,
            audioPlayback: given.audio_playback, desktopScaleFactor: given.desktop_scale_factor,
            keyboardLayout: given.keyboard_layout, keyboardType: given.keyboard_type,
            gateway: GivenGatewaySettings(given), deviceRedirection: given.device_redirection,
            redirectsSmartCards: given.redirect_smart_cards, emulatesSmartCard: given.smart_card_emulation
        )
    }

    /// Refused credentials go back to the credentials question, whichever
    /// of FreeRDP's several codes reported them.
    private static func result(for failure: RDPFailure) -> ConnectResult {
        failure.kind == .wrongCredentials ? .authenticationFailed : .failed(failure)
    }

    /// The last error, classified.
    func lastFailure(whileConnected: Bool) -> RDPFailure {
        let code = vistara_session_last_error_code(session)
        let osError = vistara_session_last_os_error(session)
        return RDPFailure(
            kind: RDPFailure.kind(
                code: code, osError: osError == 0 ? nil : osError, whileConnected: whileConnected,
                atGateway: vistara_session_failed_at_gateway(session)
            ),
            code: code,
            name: String(cString: vistara_error_name(code)),
            description: String(cString: vistara_error_description(code)),
            osError: osError == 0 ? nil : osError
        )
    }

    var lastErrorName: String {
        String(cString: vistara_session_last_error_name(session))
    }

    /// Waits for network activity and processes it. False once disconnected.
    func poll(timeoutMilliseconds: UInt32) -> Bool {
        vistara_session_poll(session, timeoutMilliseconds)
    }

    /// Sends one input event. False when not connected or sending failed.
    @discardableResult
    func send(_ event: RDPInputEvent) -> Bool {
        switch event {
        case .key(let scancode, let isDown):
            vistara_session_send_key(session, scancode.code, scancode.isExtended, isDown)
        case .lockState(let locks):
            vistara_session_send_lock_state(
                session, locks.contains(.capsLock), locks.contains(.numLock), locks.contains(.scrollLock)
            )
        case .pointerMove(let x, let y):
            vistara_session_send_pointer_move(session, x, y)
        case .pointerButton(let button, let isDown, let x, let y):
            vistara_session_send_pointer_button(session, button.rawValue, isDown, x, y)
        case .wheel(let axis, let rotation, let x, let y):
            vistara_session_send_wheel(session, axis == .horizontal, rotation, x, y)
        case .desktopSize(let width, let height, let scalePercent):
            vistara_session_request_size(session, UInt32(width), UInt32(height), UInt32(scalePercent))
        case .clipboardText, .clipboardFiles:
            offerClipboard(event)
        case .displayUpdates, .monitorLayout, .remoteApp:
            sendDisplayOrOrder(event)
        }
    }

    /// What is not input from the keyboard or pointer, or the clipboard.
    private func sendDisplayOrOrder(_ event: RDPInputEvent) -> Bool {
        switch event {
        case .displayUpdates(let allowed): vistara_session_set_display_updates(session, allowed)
        case .monitorLayout(let monitors):
            monitors.map(\.cMonitor).withUnsafeBufferPointer { buffer in
                guard let first = buffer.baseAddress else { return false }
                return vistara_session_request_layout(session, first, buffer.count)
            }
        case .remoteApp(let order): send(order)
        default: false
        }
    }

    /// This Mac's clipboard, offered in place of what was offered before.
    private func offerClipboard(_ event: RDPInputEvent) -> Bool {
        switch event {
        case .clipboardText(let text): offerClipboardText(text)
        case .clipboardFiles(let offer): offerClipboardFiles(offer)
        default: false
        }
    }

    private func offerClipboardText(_ text: String) -> Bool {
        vistara_session_offer_local_text(session, RDPClipboardText.toRemote(text))
        return true
    }

    /// The remote computer's clipboard text, if it changed, with Mac line endings.
    func takeRemoteClipboardText() -> String? {
        guard let text = vistara_session_take_remote_text(session) else { return nil }
        defer { free(text) }
        return RDPClipboardText.fromRemote(String(cString: text))
    }

    /// Whether the clipboard channel came up. For tests.
    var clipboardConnected: Bool { vistara_session_clipboard_connected(session) }
    /// Bytes of clipboard data sent to the remote computer. For tests.
    var clipboardBytesSent: UInt64 { vistara_session_clipboard_bytes_sent(session) }

    /// The cursor the server asked for, if it changed since the last call.
    func takeCursor() -> RDPCursor? {
        var cursor = vistara_cursor()
        guard vistara_session_take_cursor(session, &cursor) else { return nil }
        switch cursor.kind {
        case VISTARA_CURSOR_HIDDEN:
            return .hidden
        case VISTARA_CURSOR_IMAGE:
            let width = Int(cursor.width)
            let height = Int(cursor.height)
            guard let pixels = cursor.pixels, width > 0, height > 0 else { return .systemDefault }
            return .image(
                RDPCursorImage(
                    width: width,
                    height: height,
                    hotspotX: Int(cursor.hotspot_x),
                    hotspotY: Int(cursor.hotspot_y),
                    pixels: Data(bytes: pixels, count: width * height * 4)
                )
            )
        default:
            return .systemDefault
        }
    }

    var framebufferWidth: Int { Int(vistara_session_width(session)) }
    var framebufferHeight: Int { Int(vistara_session_height(session)) }

    /// Number of paint cycles that changed the framebuffer since connecting.
    var paintCount: UInt64 { vistara_session_paint_count(session) }

    /// The area painted since the last call, or nil when nothing changed.
    func takeDirtyRect() -> RDPFramebuffer.Rect? {
        var rect = vistara_rect()
        guard vistara_session_take_dirty(session, &rect) else { return nil }
        return .init(x: Int(rect.x), y: Int(rect.y), width: Int(rect.width), height: Int(rect.height))
    }

    /// Gives `body` the live framebuffer (32-bit BGRA rows of `stride` bytes).
    /// Returns nil when not connected. The buffer is valid only inside `body`.
    func withFramebuffer<Result>(_ body: (UnsafeBufferPointer<UInt8>, _ stride: Int) -> Result) -> Result? {
        guard let pixels = vistara_session_framebuffer(session) else { return nil }
        let stride = Int(vistara_session_stride(session))
        return body(UnsafeBufferPointer(start: pixels, count: stride * framebufferHeight), stride)
    }

    /// A copy of the framebuffer as 32-bit BGRA rows, or nil when not connected.
    func copyFramebuffer() -> [UInt8]? {
        guard let pixels = vistara_session_framebuffer(session) else { return nil }
        let byteCount = Int(vistara_session_stride(session)) * framebufferHeight
        return Array(UnsafeBufferPointer(start: pixels, count: byteCount))
    }

    func disconnect() {
        vistara_session_disconnect(session)
    }
}

extension RDPCertificate {
    /// Nil when the server's certificate cannot be read; it is then rejected.
    fileprivate init?(_ certificate: vistara_certificate) {
        let bytes = UnsafeRawBufferPointer(start: UnsafeRawPointer(certificate.pem), count: certificate.pem_length)
        guard let pem = String(bytes: bytes, encoding: .utf8) else { return nil }
        self.init(host: String(cString: certificate.host), port: certificate.port, pemChain: pem)
        isGateway = certificate.is_gateway
    }
}

extension RDPFailure {
    /// FreeRDP's name for an error code, from the linked library.
    static func freeRDPName(code: UInt32) -> String {
        String(cString: vistara_error_name(code))
    }

    /// The shim's diagnostic connection, for tests.
    static func probe(host: String, port: UInt16, timeoutMilliseconds: Int32) -> Int32 {
        vistara_probe_connection(host, port, timeoutMilliseconds)
    }
}

/// What the shim counted, for tests.
extension SessionHandle {
    /// Requests to change a read-only shared folder that were refused, in all
    /// sessions. For tests.
    static var refusedDriveRequests: UInt64 { vistara_drive_refused_count() }

    /// What the sound channel did. For tests.
    struct AudioStatus: Equatable {
        var channelLoaded: Bool
        var framesReceived: UInt64
        var framesDropped: UInt64
        var sampleRate: UInt32
        var channels: UInt32
        var outputsOpened: UInt32
        var outputChanges: UInt32
        var outputRunning: Bool
    }

    var audioStatus: AudioStatus {
        var status = vistara_audio_status()
        vistara_session_read_audio(session, &status)
        return AudioStatus(
            channelLoaded: status.channel_loaded, framesReceived: status.frames_received,
            framesDropped: status.frames_dropped, sampleRate: status.sample_rate, channels: status.channels,
            outputsOpened: status.outputs_opened, outputChanges: status.output_changes,
            outputRunning: status.output_running
        )
    }

    /// What the smart card device did: counts only.
    struct SmartCardStatus: Equatable {
        var offered: Bool
        var deviceLoaded: Bool
        var requests: UInt64
        var readerLists: UInt32
        var readersListed: UInt32
    }

    var smartCardStatus: SmartCardStatus {
        var status = vistara_smart_card_status()
        vistara_session_read_smart_cards(session, &status)
        return SmartCardStatus(
            offered: status.offered, deviceLoaded: status.device_loaded, requests: status.requests,
            readerLists: status.reader_lists, readersListed: status.readers_listed
        )
    }

    /// Makes every sound output act as if another default output was picked. For tests.
    static func pretendAudioOutputChanged() {
        vistara_audio_pretend_output_changed()
    }
}
