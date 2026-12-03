import XCTest
@testable import LeonardoSyncTransport

final class HTTPSDownloadProgressSamplerTests: XCTestCase {
    func testSmallSlowBodyCanReportMoreThanOneSample() {
        var time: TimeInterval = 10
        var sampler = HTTPSDownloadProgressSampler(uptime: { time })
        XCTAssertTrue(sampler.shouldSample(bytes: 1))
        time = 10.1
        XCTAssertFalse(sampler.shouldSample(bytes: 2))
        time = 10.4
        XCTAssertTrue(sampler.shouldSample(bytes: 3))
        time = 10.7
        XCTAssertTrue(sampler.shouldSample(bytes: 12 * 1_024))
    }

    func testProposalUploadCanRecordAnIntermediateOffsetWithinItsFirstRequest() {
        XCTAssertEqual(DesktopPeerProposalClient.proposalBytesSent(
            chunkOffset: 0, chunkBytes: 12_000, encodedBytes: 16_200, sent: 8_100), 6_000)
        XCTAssertEqual(DesktopPeerProposalClient.proposalBytesSent(
            chunkOffset: 20_000, chunkBytes: 12_000, encodedBytes: 16_200, sent: 8_100), 26_000)
        XCTAssertEqual(DesktopPeerProposalClient.proposalBytesSent(
            chunkOffset: 20_000, chunkBytes: 12_000, encodedBytes: 16_200, sent: 17_000), 32_000)
    }

    func testReceiptRouteCarriesSharedContent() {
        let path = "/v1/devices/device/projects/project/proposals/id/receipt"
        XCTAssertTrue(HTTPResponse.reportsTransfer(path: path, status: 200, expectedBodyBytes: 12_288))
        XCTAssertTrue(HTTPResponse.reportsTransfer(path: path, status: 200, expectedBodyBytes: nil))
        XCTAssertFalse(HTTPResponse.reportsTransfer(path: path, status: 200, expectedBodyBytes: 0))
        XCTAssertFalse(HTTPResponse.reportsTransfer(path: path, status: 404, expectedBodyBytes: 0))
    }
}
