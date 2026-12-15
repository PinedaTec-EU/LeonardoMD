import XCTest
import LeonardoSync
@testable import LeonardoDesktopSync

final class SyncHelperTransferPollingTests: XCTestCase {
    func testIdlePollsReuseOneConnectionAndCloseItOnCancellation() async throws {
        let polls = PollCounter()
        let receivedThreePolls = expectation(description: "Three idle polls")
        receivedThreePolls.expectedFulfillmentCount = 3

        let task = Task {
            await SyncHelperTransferPolling.run(connect: {
                polls.connected()
                return 1
            }, read: { _ in
                polls.read()
                return nil
            }, disconnect: { _ in
                polls.disconnected()
            }, update: { _ in
                receivedThreePolls.fulfill()
            }, interval: .milliseconds(50))
        }
        await fulfillment(of: [receivedThreePolls], timeout: 2)
        task.cancel()
        await task.value
        let counts = polls.snapshot
        XCTAssertEqual(counts.connections, 1)
        XCTAssertGreaterThanOrEqual(counts.reads, 3)
        XCTAssertEqual(counts.disconnects, 1)
    }
}

private final class PollCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var connections = 0
    private var reads = 0
    private var disconnects = 0

    func connected() { lock.withLock { connections += 1 } }
    func read() { lock.withLock { reads += 1 } }
    func disconnected() { lock.withLock { disconnects += 1 } }

    var snapshot: (connections: Int, reads: Int, disconnects: Int) {
        lock.withLock { (connections, reads, disconnects) }
    }
}
