import XCTest
@testable import SSHTunnelManager

final class TunnelManagerTests: XCTestCase {

    // MARK: - isInterestingErrorLine

    func testIsInterestingErrorLine_DetectsCommonSSHErrors() {
        let cases = [
            "Permission denied (publickey).",
            "ssh: connect to host bastion port 2222: Connection refused",
            "ssh: connect to host bastion port 2222: Operation timed out",
            "ssh: Could not resolve hostname bastion: nodename nor servname provided",
            "Host key verification failed.",
            "channel 2: open failed: administratively prohibited: error opening connection",
            "bind [127.0.0.1]:8080: Address already in use",
            "ssh: connect to host bastion port 2222: No route to host",
            "remote port forwarding failed for listen port 5432",
            "fatal: protocol error",
            "ssh: connect to host bastion port 2222: Network is unreachable"
        ]
        for line in cases {
            XCTAssertTrue(
                TunnelManager.isInterestingErrorLine(line),
                "Expected to flag as error: \(line)"
            )
        }
    }

    func testIsInterestingErrorLine_IsCaseInsensitive() {
        XCTAssertTrue(TunnelManager.isInterestingErrorLine("PERMISSION DENIED (publickey)"))
        XCTAssertTrue(TunnelManager.isInterestingErrorLine("Connection Refused"))
    }

    func testIsInterestingErrorLine_IgnoresBenignOutput() {
        let cases = [
            "debug1: Connection established.",
            "Authenticated to bastion ([1.2.3.4]:2222).",
            "Local forwarding listening on 127.0.0.1 port 8080.",
            "",
            "some random line"
        ]
        for line in cases {
            XCTAssertFalse(
                TunnelManager.isInterestingErrorLine(line),
                "Expected NOT to flag as error: \(line)"
            )
        }
    }

    // MARK: - shortenErrorLine

    func testShortenErrorLine_StripsSSHPrefix() {
        let input = "ssh: connect to host bastion port 2222: Connection refused"
        let output = TunnelManager.shortenErrorLine(input)
        XCTAssertEqual(output, "connect to host bastion port 2222: Connection refused")
    }

    func testShortenErrorLine_TrimsWhitespace() {
        let input = "   Permission denied (publickey).   \n"
        let output = TunnelManager.shortenErrorLine(input)
        XCTAssertEqual(output, "Permission denied (publickey).")
    }

    func testShortenErrorLine_LeavesNonSSHLineIntact() {
        let input = "Host key verification failed."
        XCTAssertEqual(TunnelManager.shortenErrorLine(input), input)
    }

    func testShortenErrorLine_TruncatesLongLines() {
        let input = String(repeating: "x", count: 500)
        let output = TunnelManager.shortenErrorLine(input)
        XCTAssertEqual(output.count, 201) // 200 chars + ellipsis
        XCTAssertTrue(output.hasSuffix("…"))
    }

    func testShortenErrorLine_PreservesLinesAtOrBelowLimit() {
        let input = String(repeating: "y", count: 200)
        let output = TunnelManager.shortenErrorLine(input)
        XCTAssertEqual(output, input)
    }
}
