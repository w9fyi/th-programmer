// IRCDDBTests.swift — Routing network messages, login steps and an optional live login

import XCTest
@testable import TH_Programmer

final class IRCDDBTests: XCTestCase {

    nonisolated deinit {}

    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func makeSession() throws -> IRCDDBSession {
        try XCTUnwrap(IRCDDBSession(callsign: "N0CALL", clientName: "Test"))
    }

    private func listeningSession() throws -> IRCDDBSession {
        var session = try makeSession()
        _ = session.start(now: start)
        _ = session.receive(":server 004 n0call-5 server 1.0", now: start)
        _ = session.receive(":n0call-5!n0call@192.0.2.1 JOIN :#dstar", now: start)
        XCTAssertEqual(session.state, .listening)
        return session
    }

    // MARK: Lines

    func testParsesPrefixAndTrailingText() {
        XCTAssertEqual(
            IRCLine.parse(":s-one!bot@192.0.2.9 PRIVMSG #dstar :hello there"),
            IRCLine(nick: "s-one", host: "192.0.2.9", command: "PRIVMSG", params: ["#dstar", "hello there"]))
        XCTAssertEqual(IRCLine.parse("PING :abc"), IRCLine(nick: "", host: "", command: "PING", params: ["abc"]))
        XCTAssertNil(IRCLine.parse(""))
        XCTAssertNil(IRCLine.parse(":onlyprefix"))
    }

    func testLineBufferJoinsSplitData() {
        var buffer = IRCLineBuffer()
        XCTAssertEqual(buffer.append(Data("PING :a\r\nPI".utf8)), ["PING :a"])
        XCTAssertEqual(buffer.append(Data("NG :b\r\n\r\n".utf8)), ["PING :b"])
    }

    // MARK: Updates

    func testParsesStationAndRepeaterUpdates() {
        XCTAssertEqual(
            IRCDDBUpdate.parse("2026-12-26 20:15:01 N0CALL__ W1AW___B extra"),
            IRCDDBUpdate(kind: .station, time: "2026-12-26 20:15:01", key: "N0CALL  ", value: "W1AW   B"))
        XCTAssertEqual(IRCDDBUpdate.parse("1 2026-12-26 20:15:01 W1AW___B W1AW___G")?.kind, .repeater)
        XCTAssertNil(IRCDDBUpdate.parse("7 2026-12-26 20:15:01 W1AW___B W1AW___G"))
        XCTAssertNil(IRCDDBUpdate.parse("2026-12-26 20:15:01 SHORT W1AW___G"))
        XCTAssertNil(IRCDDBUpdate.parse("welcome to the channel"))
    }

    // MARK: Session

    func testLoginJoinsAndListens() throws {
        var session = try makeSession()
        XCTAssertEqual(session.start(now: start).send, ["PASS :", "NICK n0call-5", "USER n0call 0 * :Test"])
        XCTAssertEqual(session.receive("PING :cookie", now: start).send, ["PONG :cookie"])
        XCTAssertEqual(session.receive(":server 004 n0call-5 server", now: start).send, ["JOIN #dstar"])
        XCTAssertEqual(session.receive(":other-1!o@h JOIN #dstar", now: start).send, [])
        XCTAssertEqual(session.receive(":n0call-5!n0call@h JOIN #dstar", now: start).send, ["WHO #dstar"])
        XCTAssertEqual(session.state, .listening)
    }

    func testNameInUseTriesTheNextThenGivesUp() throws {
        var session = try makeSession()
        _ = session.start(now: start)
        for expected in ["n0call-6", "n0call-7", "n0call-8"] {
            XCTAssertEqual(session.receive(":server 433 * x :in use", now: start).send, ["NICK \(expected)"])
        }
        _ = session.receive(":server 433 * x :in use", now: start)
        guard case .failed = session.state else { return XCTFail("Expected a failure, got \(session.state)") }
    }

    func testOnlyServersPublishUpdates() throws {
        var session = try listeningSession()
        let text = "2026-12-26 20:15:01 N0CALL__ W1AW___B"
        XCTAssertEqual(session.receive(":s-one!b@h PRIVMSG #dstar :\(text)", now: start).events.count, 1)
        XCTAssertEqual(session.receive(":other-1!b@h PRIVMSG #dstar :\(text)", now: start).events.count, 0)
    }

    func testKeepAliveAndLostConnection() throws {
        var session = try listeningSession()
        XCTAssertEqual(session.tick(now: start.addingTimeInterval(31)).send, ["PING :n0call-5"])
        _ = session.receive(":server PONG server :n0call-5", now: start.addingTimeInterval(32))
        XCTAssertEqual(session.tick(now: start.addingTimeInterval(62)).send, ["PING :n0call-5"])
        _ = session.tick(now: start.addingTimeInterval(93))
        XCTAssertEqual(session.state, .failed("The network stopped answering."))
    }

    func testLoginTimesOut() throws {
        var session = try makeSession()
        _ = session.start(now: start)
        _ = session.tick(now: start.addingTimeInterval(21))
        XCTAssertEqual(session.state, .failed("The network did not answer the login."))
    }

    func testRejectsBadCallsigns() {
        for bad in ["", "AB", "N0CALL\r\nJOIN #x", "N0 CALL", "TOOLONGCALL"] {
            XCTAssertNil(IRCDDBSession(callsign: bad, clientName: "Test"), bad)
        }
    }

    // MARK: Lookups

    private func readySession(role: IRCDDBSession.Role = .listener) throws -> IRCDDBSession {
        var session = try XCTUnwrap(IRCDDBSession(callsign: "N0CALL", clientName: "Test", role: role))
        _ = session.start(now: start)
        let me = session.nickname
        for line in [":server 004 \(me) server", ":\(me)!n0call@192.0.2.1 JOIN #dstar",
                     ":server 352 \(me) #dstar s-one 127.0.0.1 server s-one H@ :0 server",
                     ":server 352 \(me) #dstar w1aw 192.0.2.7 server w1aw-1 H :0 gateway"] {
            _ = session.receive(line, now: start)
        }
        XCTAssertEqual(session.receive(":server 315 \(me) #dstar :End", now: start).events, [.ready])
        return session
    }

    func testLookupGivesTheNewestAddress() throws {
        var session = try readySession()
        XCTAssertEqual(session.find("GROUP1"), ["PRIVMSG s-one :FIND GROUP1__"])
        _ = session.receive(":w1aw-3!w1aw@192.0.2.8 JOIN #dstar", now: start)
        let answer = ":s-one!b@h PRIVMSG \(session.nickname) :UPDATE 2026-12-26 20:15:01 GROUP1__ W1AW___A"
        XCTAssertEqual(session.receive(answer, now: start).events, [.located(
            IRCDDBRoute(callsign: "GROUP1  ", repeater: "W1AW   A", gateway: "W1AW   G", address: "192.0.2.8"))])
        XCTAssertEqual(session.receive(answer, now: start).events, [], "Only the first answer counts")
    }

    func testLookupFailures() throws {
        var session = try readySession()
        _ = session.find("GROUP1")
        XCTAssertEqual(session.receive(":s-one!b@h PRIVMSG \(session.nickname) :NOT_FOUND 0 GROUP1__", now: start).events, [.notFound("GROUP1  ")])
        _ = session.find("GROUP1")
        XCTAssertEqual(session.receive(":s-one!b@h PRIVMSG \(session.nickname) :UPDATE 2026-12-26 20:15:01 GROUP1__ K9ZZZ__A", now: start).events,
                       [.notFound("GROUP1  ")], "Its gateway is not on the network")
        _ = session.find("GROUP1")
        XCTAssertEqual(session.receive(":other-1!b@h PRIVMSG \(session.nickname) :UPDATE 2026-12-26 20:15:01 GROUP1__ W1AW___A", now: start).events, [])
    }

    func testOnlyAGatewayReportsTheStation() throws {
        let heard = IRCDDBHeard(myCall: "N0CALL", suffix: "d750", repeater: "N0CALL B", gateway: "N0CALL G",
                                yourCall: "DSTAR1  ", destination: "KN4RSC A")
        let line = "PRIVMSG s-one :UPDATE 1970-01-12 13:46:40 N0CALL__ N0CALL_B 0 N0CALL_G DSTAR1__ 00 00 00 D750 00 KN4RSC_A"
        let session = try readySession(role: .gateway)
        XCTAssertEqual(session.nickname, "n0call-1")
        XCTAssertEqual(session.report(heard, now: start), [line])
        XCTAssertTrue(IRCDDBSession.mayRoleSend(line, role: .gateway))
        XCTAssertFalse(IRCDDBSession.mayRoleSend(line, role: .listener))
        XCTAssertTrue(IRCDDBSession.mayRoleSend("PRIVMSG s-one :FIND GROUP1__", role: .listener))
        XCTAssertFalse(IRCDDBSession.mayRoleSend("PRIVMSG someone :UPDATE x", role: .gateway))
        XCTAssertFalse(IRCDDBSession.mayRoleSend("KICK #dstar someone", role: .gateway))
    }

    // MARK: Live

    /// Real, listen-only login. Runs only with THP_QUADNET_CALLSIGN set to the operator's own callsign.
    func testLiveQuadNetLogin() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let callsign = environment["THP_QUADNET_CALLSIGN"], !callsign.isEmpty else {
            throw XCTSkip("Set THP_QUADNET_CALLSIGN to try a real login")
        }
        let seconds = Double(environment["THP_QUADNET_SECONDS"] ?? "") ?? 60

        let listening = expectation(description: "logged in and listening")
        let located = expectation(description: "found a group")
        let client = IRCDDBClient()
        client.onLog = { print("QUADNET \($0)") }
        client.onEvent = { event in
            print("QUADNET EVENT \(event)")
            if event == .state(.listening) { listening.fulfill() }
            // Looking a group up is a question only; it does not call the group.
            if event == .ready { client.find("DSTAR1  ") }
            if case .located = event { located.fulfill() }
        }
        client.connect(callsign: callsign)
        wait(for: [listening, located], timeout: 45)

        let listened = expectation(description: "listened")
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { listened.fulfill() }
        wait(for: [listened], timeout: seconds + 10)
        client.disconnect()
        RunLoop.main.run(until: Date().addingTimeInterval(3))
    }
}
