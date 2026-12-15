#if os(macOS)
import Foundation
import LeonardoSync

enum SyncHelperTransferPolling {
    static func run<Connection>(connect: () throws -> Connection,
                                read: (Connection) async throws -> SyncTransferProgress?,
                                disconnect: (Connection) -> Void,
                                update: @MainActor @Sendable (SyncTransferProgress?) -> Void,
                                interval: Duration = .milliseconds(500)) async {
        while !Task.isCancelled {
            do {
                let connection = try connect()
                defer { disconnect(connection) }
                while !Task.isCancelled {
                    let progress = try await read(connection)
                    try Task.checkCancellation()
                    await update(progress)
                    try await Task.sleep(for: interval)
                }
            } catch {
                guard !Task.isCancelled else { return }
                await update(nil)
                do { try await Task.sleep(for: .seconds(2)) }
                catch { return }
            }
        }
    }
}
#endif
