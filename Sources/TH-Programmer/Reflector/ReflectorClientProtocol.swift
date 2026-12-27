// ReflectorClientProtocol.swift — Abstract protocol for D-STAR reflector clients

import Foundation

/// Protocol abstracting DExtra and DCS reflector clients so the gateway
/// can work with either without caring about the underlying network protocol.
protocol ReflectorClientProtocol: AnyObject, Sendable {
    var onVoiceFrame: ((DVFrame) -> Void)? { get set }
    var onHeaderReceived: ((String) -> Void)? { get set }
    var onStateChange: ((ReflectorConnectionState) -> Void)? { get set }
    /// Problems, worded for the user.
    var onError: ((String) -> Void)? { get set }
    /// Details for the connection log only.
    var onLog: ((String) -> Void)? { get set }
    var state: ReflectorConnectionState { get }

    func connect(hostname: String, module: Character, callsign: String, localModule: Character)
    func disconnect()
    func sendVoiceFrame(_ frame: DVFrame)
    func sendHeader(streamID: UInt16, myCallsign: String, yourCallsign: String, rpt1Callsign: String, rpt2Callsign: String)
    func sendRawHeader(streamID: UInt16, headerPayload: Data)
    /// Why a transmission with these callsigns cannot be sent, worded for the user.
    func problem(myCallsign: String, yourCallsign: String) -> String?
}

extension ReflectorClientProtocol {
    func problem(myCallsign: String, yourCallsign: String) -> String? { nil }
}
