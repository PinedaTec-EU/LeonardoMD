import Foundation
import OSLog
import LeonardoSync

public struct DirectHTTPSRouter: Sendable {
    private let authority: DirectSyncAuthority
    private let logger = Logger(subsystem: "eu.pinedatec.LeonardoMD", category: "sync-api")
    private let now: @Sendable () -> Date
    public init(authority: DirectSyncAuthority, now: @escaping @Sendable () -> Date) {
        self.authority = authority
        self.now = now
    }

    private struct PairingStart: Codable {
        let deviceName: String
        let credential: String
        let invitation: PairingInvitation?
        let kind: PairingClientKind?
        let capabilities: Set<DirectCapability>?
    }

    public func respond(to request: HTTPRequest) async -> HTTPResponse {
        let response = await route(request)
        logger.info("sync_http_completed method=\(request.method, privacy: .public) status=\(response.status, privacy: .public)")
        return response
    }

    private func route(_ request: HTTPRequest) async -> HTTPResponse {
        do {
            if request.method == "POST", request.path == "/v1/pair/request" {
                let input = try JSONDecoder().decode(PairingStart.self, from: request.body)
                let result = try await authority.beginPairing(deviceName: input.deviceName, credential: input.credential,
                                                             invitation: input.invitation, now: now(), kind: input.kind ?? .readOnly,
                                                             capabilities: input.capabilities ?? [])
                return try json(result, status: 202)
            }
            let path = request.path.split(separator: "/", omittingEmptySubsequences: false)
            guard ["GET", "POST"].contains(request.method), path.count >= 5, path[0].isEmpty, path[1] == "v1",
                  path[2] == "devices", let deviceID = UUID(uuidString: String(path[3])),
                  let header = request.headers["authorization"], header.hasPrefix("Bearer ") else {
                return HTTPResponse(status: 401)
            }
            let credential = String(header.dropFirst(7))
            let supportsLeonardoFormats = request.headers[DirectReadCapability.headerName]
                == DirectReadCapability.readOnlyLeonardoFormatsV1.rawValue
            let supportsPackages = request.headers[DirectReadCapability.packageHeaderName]
                == DirectReadCapability.readOnlyPackagesV1
            if request.method == "POST", path.count == 5, path[4] == "capabilities" {
                guard request.body.count <= 4 * 1_024 else { return HTTPResponse(status: 413) }
                let update = try JSONDecoder().decode(DirectCapabilityUpdate.self, from: request.body)
                return try json(await authority.updateCapabilities(deviceID: deviceID, credential: credential,
                                                                    update: update, now: now()))
            }
            if request.method == "GET", path.count == 5, path[4] == "status" {
                return try json(await authority.status(deviceID: deviceID, credential: credential, now: now(),
                                                       supportsLeonardoFormats: supportsLeonardoFormats, supportsPackages: supportsPackages))
            }
            if request.method == "GET", path.count == 6, path[4] == "rubrics", path[5] == "requests" {
                return try json(await authority.rubricRequests(deviceID: deviceID, credential: credential, now: now()))
            }
            if request.method == "POST", path.count == 8, path[4] == "rubrics", path[5] == "requests",
               let requestID = UUID(uuidString: String(path[6])) {
                guard request.body.isEmpty else { return HTTPResponse(status: 400) }
                if path[7] == "accept" {
                    return try json(await authority.acceptRubricRequest(deviceID: deviceID, credential: credential,
                                                                         requestID: requestID, now: now()))
                }
                if path[7] == "reject" {
                    return try json(await authority.rejectRubricRequest(deviceID: deviceID, credential: credential,
                                                                         requestID: requestID, now: now()))
                }
            }
            if request.method == "POST", path.count == 6, path[4] == "rubrics", path[5] == "responses" {
                guard request.body.count <= RubricResponse.maximumEncodedBytes else { return HTTPResponse(status: 413) }
                let response = try JSONDecoder().decode(RubricResponse.self, from: request.body)
                return try json(await authority.submitRubricResponse(deviceID: deviceID, credential: credential,
                                                                      response: response, now: now()))
            }
            if path.count == 7, path[4] == "projects", let projectID = UUID(uuidString: String(path[5])) {
                if request.method == "POST", path[6] == "form-completion" {
                    guard request.body.count <= HTTPRequestParser.maximumBodyBytes else {
                        return HTTPResponse(status: 413)
                    }
                    let command = try JSONDecoder().decode(RemoteFormCompletionCommand.self, from: request.body)
                    return try json(await authority.completeForm(deviceID: deviceID, credential: credential,
                                                                projectID: projectID, command: command))
                }
                if request.method == "GET", path[6] == "catalogue" {
                    return try json(await authority.catalogue(deviceID: deviceID, credential: credential,
                        projectID: projectID, supportsLeonardoFormats: supportsLeonardoFormats, supportsPackages: supportsPackages))
                }
                if request.method == "POST", path[6] == "file" {
                    guard request.body.count <= 8 * 1_024 else { return HTTPResponse(status: 413) }
                    let input = try JSONDecoder().decode(RemoteFileRequest.self, from: request.body)
                    return try json(await authority.file(deviceID: deviceID, credential: credential,
                        projectID: projectID, request: input, supportsLeonardoFormats: supportsLeonardoFormats, supportsPackages: supportsPackages))
                }
            }
            if request.method == "GET", path.count == 7, path[4] == "projects", path[6] == "snapshot", let projectID = UUID(uuidString: String(path[5])) {
                return try await snapshotResponse(deviceID: deviceID, credential: credential, projectID: projectID,
                                                  supportsLeonardoFormats: supportsLeonardoFormats)
            }
            if request.method == "GET", path.count == 9, path[4] == "projects", path[6] == "proposals", path[8] == "receipt",
               let projectID = UUID(uuidString: String(path[5])), let proposalID = UUID(uuidString: String(path[7])) {
                guard let receipt = try await authority.proposalReceipt(deviceID: deviceID, credential: credential,
                    projectID: projectID, proposalID: proposalID) else {
                    return HTTPResponse(status: 404)
                }
                return try json(receipt)
            }
            if request.method == "POST", path.count == 9, path[4] == "projects", path[6] == "proposals", path[8] == "ack",
               let projectID = UUID(uuidString: String(path[5])), let proposalID = UUID(uuidString: String(path[7])) {
                guard request.body.count <= 8 * 1_024 else { return HTTPResponse(status: 413) }
                let proof = try JSONDecoder().decode(DesktopPeerReceiptAcknowledgement.self, from: request.body)
                try await authority.acknowledgeProposal(deviceID: deviceID, credential: credential,
                    projectID: projectID, proposalID: proposalID, proof: proof)
                return HTTPResponse(status: 204)
            }
            if request.method == "POST", path.count == 8, path[4] == "projects", path[6] == "proposals",
               let projectID = UUID(uuidString: String(path[5])) {
                guard request.body.count <= HTTPRequestParser.maximumBodyBytes else { return HTTPResponse(status: 413) }
                if path[7] == "chunk" {
                    let chunk = try JSONDecoder().decode(DesktopPeerUploadChunk.self, from: request.body)
                    guard chunk.upload.projectID == projectID else { return HTTPResponse(status: 400) }
                    return try json(await authority.appendUpload(deviceID: deviceID, credential: credential,
                        chunk: chunk))
                }
                let upload = try JSONDecoder().decode(DesktopPeerUpload.self, from: request.body)
                guard upload.projectID == projectID else { return HTTPResponse(status: 400) }
                if path[7] == "begin" {
                    return try json(await authority.beginUpload(deviceID: deviceID, credential: credential,
                        upload: upload))
                }
                if path[7] == "submit" {
                    return try json(await authority.submitUpload(deviceID: deviceID, credential: credential,
                        upload: upload), status: 202)
                }
            }
            return HTTPResponse(status: 404)
        } catch PairingError.disabled { return HTTPResponse(status: 503) }
        catch DirectAuthorityError.busy { return HTTPResponse(status: 503) }
        catch SyncError.revoked { return HTTPResponse(status: 403) }
        catch PairingError.invalidProject { return HTTPResponse(status: 403) }
        catch is PairingError { return HTTPResponse(status: 401) }
        catch SyncError.readOnly { return HTTPResponse(status: 403) }
        catch SyncError.outsideScope { return HTTPResponse(status: 403) }
        catch SyncError.publicationPending { return HTTPResponse(status: 409) }
        catch SyncError.sizeLimitExceeded { return HTTPResponse(status: 413) }
        catch let failure as CorpusReadFailure {
            // Catalogue and on-demand file routes keep the previous HTTP size-limit contract.
            // Snapshot downloads return scoped diagnostics; these routes expose only status.
            logger.error("sync_resource_read_failed reason=\(failure.reason.rawValue, privacy: .public)")
            return HTTPResponse(status: failure.reason == .sourceUnavailable ? 500 : 413)
        }
        catch SyncError.invalidSnapshot { return HTTPResponse(status: 400) }
        catch RemoteFormCompletionError.unsupported { return HTTPResponse(status: 404) }
        catch RemoteFormCompletionError.invalidCommand { return HTTPResponse(status: 400) }
        catch RemoteFormCompletionError.busy { return HTTPResponse(status: 423) }
        catch RemoteFormCompletionError.staleRevision { return HTTPResponse(status: 409) }
        catch RemoteFormCompletionError.inactive { return HTTPResponse(status: 410) }
        catch RemoteFormCompletionError.invalidResponse { return HTTPResponse(status: 422) }
        catch RubricExchangeError.unsupported { return HTTPResponse(status: 404) }
        catch RubricExchangeError.notFound { return HTTPResponse(status: 404) }
        catch RubricExchangeError.expired { return HTTPResponse(status: 409) }
        catch RubricExchangeError.invalidTransition { return HTTPResponse(status: 409) }
        catch RubricExchangeError.conflict { return HTTPResponse(status: 409) }
        catch RubricExchangeError.invalidPayload { return HTTPResponse(status: 400) }
        catch RubricExchangeError.storageFailure { return HTTPResponse(status: 500) }
        catch is DecodingError { return HTTPResponse(status: 400) }
        catch { return HTTPResponse(status: 500) }
    }

    private func snapshotResponse(deviceID: UUID, credential: String, projectID: UUID,
                                 supportsLeonardoFormats: Bool) async throws -> HTTPResponse {
        // Authorize before returning project-specific diagnostics. No source paths or sizes for denied clients.
        let authorizedDescriptor = try await authority.snapshotDescriptor(deviceID: deviceID, credential: credential,
                                                                           projectID: projectID)
        do {
            return try json(await authority.snapshot(deviceID: deviceID, credential: credential,
                projectID: projectID, supportsLeonardoFormats: supportsLeonardoFormats))
        } catch let failure as CorpusReadFailure {
            let descriptor = try await authority.snapshotDescriptor(deviceID: deviceID, credential: credential, projectID: projectID)
            let safe = Self.sanitizedSnapshotFailure(failure, authorizedBy: authorizedDescriptor,
                                                    currentlyAuthorizedBy: descriptor)
            logger.error("sync_snapshot_failed reason=\(safe.reason.rawValue, privacy: .public)")
            return try json(safe, status: safe.reason == .sourceUnavailable ? 500 : 413)
        } catch let error as SyncError { throw error }
        catch let error as PairingError { throw error }
        catch let error as DirectAuthorityError { throw error }
        catch {
            _ = try await authority.snapshotDescriptor(deviceID: deviceID, credential: credential, projectID: projectID)
            let underlying = error as NSError
            logger.error("sync_snapshot_failed category=source_read code=\(underlying.code, privacy: .public)")
            return try json(CorpusReadFailure(reason: .sourceUnavailable), status: 500)
        }
    }

    static func sanitizedSnapshotFailure(_ failure: CorpusReadFailure,
                                         authorizedBy original: SharedProjectDescriptor,
                                         currentlyAuthorizedBy current: SharedProjectDescriptor) -> CorpusReadFailure {
        let sameSelection = original.scope == current.scope && original.selection == current.selection
        let path = failure.path.flatMap { candidate -> String? in
            guard (try? current.scope.validate(candidate)) != nil else { return nil }
            if let selection = current.selection, (try? selection.validate(candidate)) == nil { return nil }
            return candidate
        }
        return CorpusReadFailure(reason: failure.reason, path: path,
                                 observed: sameSelection ? failure.observed : nil,
                                 limit: sameSelection ? failure.limit : nil)
    }

    private func json<Value: Encodable>(_ value: Value, status: Int = 200) throws -> HTTPResponse {
        HTTPResponse(status: status, body: try JSONEncoder().encode(value))
    }
}
