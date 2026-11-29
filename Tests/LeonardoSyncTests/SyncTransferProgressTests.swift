import XCTest
@testable import LeonardoSync

final class SyncTransferProgressTests: XCTestCase {
    @MainActor
    func testSampledRateExcludesPreviouslyTransferredBytesAndFinishingClearsProgress() async throws {
        var time = 10.0
        let transfers = SyncTransfers(uptime: { time })
        let id = transfers.begin(isUpload: true, total: 1_000, transferred: 400)
        XCTAssertEqual(try XCTUnwrap(transfers.current?.fraction), 0.4, accuracy: 0.001)
        XCTAssertNil(transfers.current?.bytesPerSecond)

        time = 10.5
        transfers.record(id, bytes: 600, total: 1_000)
        XCTAssertEqual(transfers.current?.bytesPerSecond, 400)
        time = 10.6
        transfers.record(id, bytes: 700, total: 1_000)
        XCTAssertEqual(transfers.current?.transferredBytes, 600)
        time = 11
        transfers.record(id, bytes: 850, total: 1_000)
        XCTAssertEqual(transfers.current?.bytesPerSecond, 500)

        transfers.finish(id)
        transfers.record(id, bytes: 900, total: 1_000)
        XCTAssertNil(transfers.current)
    }

    @MainActor
    func testOverlappingTransfersKeepTheDisplayedBarStable() async {
        var time = 0.0
        let transfers = SyncTransfers(uptime: { time })
        let download = transfers.begin(isUpload: false)
        time = 1
        let upload = transfers.begin(isUpload: true, total: 100)
        time = 2
        transfers.record(upload, bytes: 25, total: 100)
        XCTAssertEqual(transfers.current?.isUpload, false)
        XCTAssertNil(transfers.current?.fraction)

        transfers.finish(download)
        XCTAssertEqual(transfers.current?.fraction, 0.25)
        transfers.finish(upload)
        XCTAssertNil(transfers.current)
    }
}
