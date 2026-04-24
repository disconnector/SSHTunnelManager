import XCTest
import Combine
@testable import SSHTunnelManager

final class TunnelLoggerTests: XCTestCase {
    private var tempDir: URL!
    private var cancellables: Set<AnyCancellable> = []

    override func setUpWithError() throws {
        tempDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("SSHTunnelManagerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        cancellables.removeAll()
        if let dir = tempDir {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    // MARK: - Helpers

    private func waitForEntries(logger: TunnelLogger,
                                tunnelID: UUID,
                                count: Int,
                                timeout: TimeInterval = 2.0) {
        let exp = expectation(description: "entries reached \(count)")
        exp.assertForOverFulfill = false
        logger.$entries
            .sink { map in
                if (map[tunnelID]?.count ?? 0) >= count {
                    exp.fulfill()
                }
            }
            .store(in: &cancellables)
        wait(for: [exp], timeout: timeout)
    }

    // MARK: - Tests

    func testLogAppendsEntry() {
        let logger = TunnelLogger(directory: tempDir)
        let id = UUID()

        logger.log(id, kind: .info, message: "hello")
        waitForEntries(logger: logger, tunnelID: id, count: 1)

        let entries = logger.entries[id] ?? []
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?.message, "hello")
        XCTAssertEqual(entries.first?.kind, .info)
    }

    func testEmptyMessageIsIgnored() {
        let logger = TunnelLogger(directory: tempDir)
        let id = UUID()

        logger.log(id, kind: .info, message: "   \n\t  ")
        // Fire a follow-up entry we can wait on, to be sure main queue has drained.
        logger.log(id, kind: .info, message: "real")
        waitForEntries(logger: logger, tunnelID: id, count: 1)

        XCTAssertEqual(logger.entries[id]?.count, 1)
        XCTAssertEqual(logger.entries[id]?.first?.message, "real")
    }

    func testRingBufferCap() {
        let logger = TunnelLogger(maxEntriesPerTunnel: 5, directory: tempDir)
        let id = UUID()

        for i in 0..<20 {
            logger.log(id, kind: .info, message: "msg\(i)")
        }
        waitForEntries(logger: logger, tunnelID: id, count: 5)
        // Give main queue a beat to finish all pending appends.
        let settleExp = expectation(description: "settle")
        DispatchQueue.main.async { settleExp.fulfill() }
        wait(for: [settleExp], timeout: 1.0)

        let entries = logger.entries[id] ?? []
        XCTAssertEqual(entries.count, 5)
        XCTAssertEqual(entries.map(\.message), ["msg15", "msg16", "msg17", "msg18", "msg19"])
    }

    func testClearRemovesInMemoryAndOnDisk() {
        let logger = TunnelLogger(directory: tempDir)
        let id = UUID()

        logger.log(id, kind: .info, message: "one")
        waitForEntries(logger: logger, tunnelID: id, count: 1)
        logger._flushForTesting()

        let fileURL = logger.logFileURL(for: id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))

        logger.clear(id)
        // Wait for main-queue clear and disk-queue removal.
        let exp = expectation(description: "cleared")
        logger.$entries
            .sink { if ($0[id]?.isEmpty ?? true) { exp.fulfill() } }
            .store(in: &cancellables)
        wait(for: [exp], timeout: 2.0)
        logger._flushForTesting()

        XCTAssertTrue((logger.entries[id] ?? []).isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path))
    }

    func testAttachParsesNewlineDelimitedLines() {
        let logger = TunnelLogger(directory: tempDir)
        let id = UUID()
        let pipe = Pipe()

        logger.attach(pipe: pipe, tunnelID: id)

        // Write "line1\nline2\npartial" — the trailing "partial" (no newline)
        // should NOT appear yet.
        let data = Data("line1\nline2\npartial".utf8)
        try? pipe.fileHandleForWriting.write(contentsOf: data)

        waitForEntries(logger: logger, tunnelID: id, count: 2, timeout: 3.0)

        let messages = (logger.entries[id] ?? []).map(\.message)
        XCTAssertEqual(messages, ["line1", "line2"])
    }

    func testFileRotationWhenExceedingMaxSize() {
        // Very small max so the test runs quickly.
        let logger = TunnelLogger(maxFileSize: 128, directory: tempDir)
        let id = UUID()
        let fileURL = logger.logFileURL(for: id)
        let rotatedURL = fileURL.appendingPathExtension("1")

        // Each entry line is ~50 bytes incl. timestamp prefix, so a few entries
        // will push the file past 128 bytes and trigger rotation on the next write.
        for i in 0..<10 {
            logger.log(id, kind: .info, message: "padding-message-\(i)-xxxxxxxxxxxxxxxxxxxxxx")
        }
        logger._flushForTesting()

        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path),
                      "current log file should exist after rotation")
        XCTAssertTrue(FileManager.default.fileExists(atPath: rotatedURL.path),
                      "rotated .1 file should exist")
    }
}
