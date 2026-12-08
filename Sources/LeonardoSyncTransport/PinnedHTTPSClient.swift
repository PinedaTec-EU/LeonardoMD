import Foundation
import Security
import CryptoKit
import LeonardoSync

/// Certificate pin is obtained by QR or explicit cross-check, never by accepting a TLS failure.
public final class PinnedHTTPSClient: NSObject, URLSessionDelegate, URLSessionTaskDelegate, @unchecked Sendable {
    private let certificateFingerprint: Data
    private let endpoint: URL
    private let maximumResponseBytes: Int

    public init(endpoint: URL, certificateFingerprint: Data, maximumResponseBytes: Int = 300 * 1_024 * 1_024,
                allowPrivateOverlay: Bool = false) throws {
        guard endpoint.scheme == "https", let host = endpoint.host,
              LocalNetworkAddress.isAllowed(host, allowPrivateOverlay: allowPrivateOverlay),
              endpoint.user == nil, endpoint.password == nil, endpoint.query == nil, endpoint.fragment == nil,
              endpoint.path.isEmpty || endpoint.path == "/", certificateFingerprint.count == 32, maximumResponseBytes > 0 else {
            throw TransportError.invalidEndpoint
        }
        self.endpoint = endpoint
        self.certificateFingerprint = certificateFingerprint
        self.maximumResponseBytes = maximumResponseBytes
    }

    public func request(method: String, path: String, credential: String? = nil, body: Data? = nil,
                        supportsReadOnlyLeonardoFormats: Bool = false, supportsReadOnlyPackages: Bool = false,
                        supportsReadOnlyPackages: Bool = false,
                 returnWithoutReadingBodyForStatuses: Set<Int> = [], fileTransferKey: String? = nil, fileTransferKey: String? = nil) async throws -> HTTPResponse {
        try await request(method: method, path: path, credential: credential, body: body,
                          supportsReadOnlyLeonardoFormats: supportsReadOnlyLeonardoFormats,
                          supportsReadOnlyPackages: supportsReadOnlyPackages,
                          returnWithoutReadingBodyForStatuses: returnWithoutReadingBodyForStatuses,
                          fileTransferKey: fileTransferKey, uploadProgress: nil)
    }

    func request(method: String, path: String, credential: String?, body: Data?,
                 supportsReadOnlyLeonardoFormats: Bool = false,
                 returnWithoutReadingBodyForStatuses: Set<Int> = [],
                 uploadProgress: (@Sendable (Int64, Int64) async -> Void)?) async throws -> HTTPResponse {
        guard ["GET", "POST"].contains(method), path.hasPrefix("/v1/"), !path.contains("?"), !path.contains("#"),
              !path.contains(".."), !path.contains("%"), (body?.count ?? 0) <= HTTPRequestParser.maximumBodyBytes else {
            throw TransportError.malformedRequest
        }
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        components.path = path
        guard let url = components.url else { throw TransportError.invalidEndpoint }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if supportsReadOnlyLeonardoFormats {
            request.setValue(DirectReadCapability.readOnlyLeonardoFormatsV1.rawValue,
                             forHTTPHeaderField: DirectReadCapability.headerName)
        }
        if supportsReadOnlyPackages {
            request.setValue(DirectReadCapability.readOnlyPackagesV1,
                             forHTTPHeaderField: DirectReadCapability.packageHeaderName)
        }
        if let credential {
            guard credential.count == 64, credential.allSatisfy(\.isHexDigit) else { throw TransportError.malformedRequest }
            request.setValue("Bearer " + credential, forHTTPHeaderField: "Authorization")
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let operation = HTTPSFailureDiagnostics.Operation(path: path)
        let endpointName = url.lastPathComponent
        let reportsUpload = ["form-completion", "responses"].contains(endpointName)
        let upload = reportsUpload ? await SyncTransfers.shared.begin(isUpload: true, total: body.map { Int64($0.count) }) : nil
        let taskDelegate: any URLSessionTaskDelegate
        if let uploadProgress {
            taskDelegate = TransferUploadDelegate(client: self, report: uploadProgress)
        } else if let upload {
            taskDelegate = TransferUploadDelegate(client: self) { sent, expected in
                await SyncTransfers.shared.record(upload, bytes: sent, total: expected > 0 ? expected : nil)
            }
        } else {
            taskDelegate = self
        }

        let (bytes, response): (URLSession.AsyncBytes, URLResponse)
        do {
            (bytes, response) = try await session.bytes(for: request, delegate: taskDelegate)
        } catch {
            if let upload { await SyncTransfers.shared.finish(upload) }
            throw HTTPSFailureDiagnostics.annotate(error, operation: operation, httpStatusCode: nil,
                                                   receivedBodyBytes: 0, expectedBodyBytes: nil)
        }
        if let upload { await SyncTransfers.shared.finish(upload) }
        guard let response = response as? HTTPURLResponse, response.url == url else { throw TransportError.unexpectedResponse }
        if returnWithoutReadingBodyForStatuses.contains(response.statusCode) {
            return HTTPResponse(status: response.statusCode, body: Data())
        }
        guard response.expectedContentLength <= maximumResponseBytes else { throw TransportError.responseTooLarge }
        let expectedBodyBytes = response.expectedContentLength >= 0 ? response.expectedContentLength : nil
        let reportsDownload = HTTPResponse.reportsTransfer(path: path, status: response.statusCode,
                                                           expectedBodyBytes: expectedBodyBytes)
        let download = reportsDownload ? await SyncTransfers.shared.begin(isUpload: false, total: expectedBodyBytes, fileKey: fileTransferKey) : nil

        var data = Data()
        var progressSampler = HTTPSDownloadProgressSampler()
        do {
            for try await byte in bytes {
                guard data.count < maximumResponseBytes else { throw TransportError.responseTooLarge }
                data.append(byte)
                if let download, progressSampler.shouldSample(bytes: data.count) {
                    await SyncTransfers.shared.record(download, bytes: Int64(data.count), total: expectedBodyBytes)
                }
            }
        } catch {
            if let download { await SyncTransfers.shared.finish(download) }
            throw HTTPSFailureDiagnostics.annotate(error, operation: operation, httpStatusCode: response.statusCode,
                                                   receivedBodyBytes: data.count, expectedBodyBytes: expectedBodyBytes)
        }
        if let download { await SyncTransfers.shared.finish(download) }
        return HTTPResponse(status: response.statusCode, body: data)
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                           completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        urlSession(session, didReceive: challenge, completionHandler: completionHandler)
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask,
                           willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                           completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    public func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                           completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust,
              let certificates = SecTrustCopyCertificateChain(trust) as? [SecCertificate],
              let certificate = certificates.first else { completionHandler(.cancelAuthenticationChallenge, nil); return }
        let actual = Data(SHA256.hash(data: SecCertificateCopyData(certificate) as Data))
        guard actual == certificateFingerprint else { completionHandler(.cancelAuthenticationChallenge, nil); return }
        // A pinned self-signed certificate is the trust anchor; retain signature/validity checks.
        guard SecTrustSetAnchorCertificates(trust, [certificate] as CFArray) == errSecSuccess,
              SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess,
              SecTrustSetPolicies(trust, SecPolicyCreateBasicX509()) == errSecSuccess,
              SecTrustEvaluateWithError(trust, nil) else { completionHandler(.cancelAuthenticationChallenge, nil); return }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}

private final class TransferUploadDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    let client: PinnedHTTPSClient
    let report: @Sendable (Int64, Int64) async -> Void

    init(client: PinnedHTTPSClient, report: @escaping @Sendable (Int64, Int64) async -> Void) {
        self.client = client
        self.report = report
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        Task { await report(totalBytesSent, totalBytesExpectedToSend) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        client.urlSession(session, task: task, didReceive: challenge, completionHandler: completionHandler)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        client.urlSession(session, task: task, willPerformHTTPRedirection: response, newRequest: request,
                          completionHandler: completionHandler)
    }
}
