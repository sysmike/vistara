internal import CFreeRDP
import Foundation

extension SessionHandle {
    /// Carries the Swift closure for gateway messages through the C
    /// callback's context pointer.
    final class GatewayMessageDecider {
        let decide: (RDPGatewayMessage) -> Bool

        init(_ decide: @escaping (RDPGatewayMessage) -> Bool) {
            self.decide = decide
        }
    }

    /// The C callback: turns the gateway's UTF-16 text into a message and asks
    /// the Swift closure behind the context pointer. Its arguments: context,
    /// consent, must be shown, requires consent, text, and text length.
    static let askGatewayMessageDecider: vistara_gateway_message_decider = {
        guard let context = $0 else { return false }
        let text = String(decoding: UnsafeBufferPointer(start: $4, count: $5), as: UTF16.self)
        let message = RDPGatewayMessage(
            kind: $1 ? .consent : .notice,
            text: text.trimmingCharacters(in: CharacterSet(charactersIn: "\0")),
            mustBeShown: $2,
            requiresConsent: $3
        )
        return Unmanaged<GatewayMessageDecider>.fromOpaque(context).takeUnretainedValue().decide(message)
    }
}

extension SessionHandle {
    /// The gateway settings FreeRDP holds, read back after `connect`. For tests.
    struct GivenGatewaySettings: Equatable {
        var enabled: Bool
        /// FreeRDP's TSC_PROXY_MODE_*: 0 never, 1 always.
        var usageMethod: UInt32
        var bypassesLocalAddresses: Bool
        var httpTransport: Bool
        var webSockets: Bool
        var rpcTransport: Bool
        var udpTransport: Bool
        var usesSameCredentials: Bool
        var port: UInt32

        init(_ given: vistara_security_settings) {
            enabled = given.gateway_enabled
            usageMethod = given.gateway_usage_method
            bypassesLocalAddresses = given.gateway_bypass_local
            httpTransport = given.gateway_http_transport
            webSockets = given.gateway_websockets
            rpcTransport = given.gateway_rpc_transport
            udpTransport = given.gateway_udp_transport
            usesSameCredentials = given.gateway_same_credentials
            port = given.gateway_port
        }
    }
}
