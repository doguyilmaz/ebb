import Foundation

/// A closed set of local maintenance tasks. No shell, user command strings,
/// elevated privileges or reference-application scripts are executed.
public actor MaintenanceService {
    private let demo: Bool
    private let execute: @Sendable (MaintenanceCommand) async throws -> Void
    private var running = false

    public init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        demo = environment["EBB_SANDBOX"] == "1"
        let process = BoundedMaintenanceProcess()
        execute = { try await process.run($0) }
    }

    init(environment: [String: String], execute: @escaping @Sendable (MaintenanceCommand) async throws -> Void) {
        demo = environment["EBB_SANDBOX"] == "1"
        self.execute = execute
    }

    public func reviewSpotlightFolder(_ url: URL) throws -> SpotlightFolder {
        try Task.checkCancellation()
        return try SpotlightFolderIdentity.capture(url)
    }

    public func run(_ task: MaintenanceTask) async throws {
        guard !demo else { throw MaintenanceError.demo }
        guard !running else { throw MaintenanceError.busy }
        running = true
        defer { running = false }
        try Task.checkCancellation()
        if case .spotlightFolder(let folder)=task { try SpotlightFolderIdentity.validate(folder) }
        for command in task.commands {
            try Task.checkCancellation()
            try await execute(command)
        }
    }
}
