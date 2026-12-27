// QuadNetGroup.swift — Talk groups on the QuadNet routing network

import Foundation

/// A QuadNet talk group. Everyone who has joined hears everyone else.
struct QuadNetGroup: Equatable, Identifiable, Sendable {
    /// All eight characters, space padded: calling this joins and talks.
    let callsign: String
    /// Calling this leaves.
    let leaveCallsign: String
    let title: String
    /// The group forgets a station that has not transmitted for this long.
    let timeoutMinutes: Int

    var id: String { callsign }

    /// Such as "DSTAR1" or "QNET20 C".
    var name: String { callsign.trimmingCharacters(in: .whitespaces) }
    var menuTitle: String { "\(name), \(title)" }

    private init(_ callsign: String, leave: String, _ title: String, timeout: Int = 300) {
        self.callsign = callsign.padding(toLength: 8, withPad: " ", startingAt: 0)
        leaveCallsign = leave
        self.title = title
        timeoutMinutes = timeout
    }

    /// The groups listed at openquad.net on 2026-12-26.
    static let all = [
        QuadNetGroup("DSTAR1", leave: "DSTAR1 T", "QuadNet Array"),
        QuadNetGroup("QNET20 C", leave: "QNET20 Z", "QuadNet Tech Chat"),
        QuadNetGroup("PISTAR", leave: "PISTAR T", "Pi-Star Multi-Link"),
        QuadNetGroup("HTSPOT", leave: "HTSPOT T", "Hot-Spot Talk Group"),
        QuadNetGroup("QK4NWS", leave: "QK4NWS T", "K4NWS Alabama", timeout: 600),
        QuadNetGroup("CTDSTR C", leave: "CTDSTR T", "Connecticut", timeout: 600),
        QuadNetGroup("DELINK", leave: "DELINK T", "Delaware"),
        QuadNetGroup("NYCQNS T", leave: "NYCQNS X", "New York City and Metro Area"),
    ]

    /// Read what someone typed: "DSTAR1", "qnet20" and "QNET20 C" all work.
    static func typed(_ text: String) -> QuadNetGroup? {
        let compact = text.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        return all.first { group in
            compact == group.name.filter { $0 != " " } || compact == group.callsign.prefix(6)
        }
    }

    /// The group that a TO callsign joins, matched on all eight characters.
    static func joined(by yourCall: String) -> QuadNetGroup? { all.first { $0.callsign == yourCall } }
    static func left(by yourCall: String) -> QuadNetGroup? { all.first { $0.leaveCallsign == yourCall } }
}
