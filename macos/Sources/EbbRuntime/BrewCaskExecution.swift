import Foundation

enum BrewCaskExecution {
    static func run(_ executable: String, _ arguments: [String], _ environment: [String: String], _ timeout: Double, _ applications: [BrewApplication]) async throws -> OwnedProcessOutput {
        if applications.isEmpty { return try await OwnedProcessRunner.run(executable: executable, arguments: arguments, environment: environment, timeout: timeout) }
        return try await guarded(applications: applications, makeMonitor: { try BrewLaunchMonitor(applications: applications) }, running: { await BrewRunningApplications.snapshot() }) {
            try await OwnedProcessRunner.run(executable: executable, arguments: arguments, environment: environment, timeout: timeout)
        }
    }
    static func guarded(applications: [BrewApplication], makeMonitor: @MainActor @Sendable () throws -> BrewLaunchMonitor, running: @escaping @Sendable () async -> [BrewRunningApplication], operation: @escaping @Sendable () async throws -> OwnedProcessOutput) async throws -> OwnedProcessOutput {
        try Task.checkCancellation()
        let monitor = try await makeMonitor()
        let events = monitor.events
        do {
            let result = try await withThrowingTaskGroup(of: OwnedProcessOutput.self) { group in
                group.addTask {
                    try Task.checkCancellation()
                    let active = await running()
                    if let open = active.first(where: { app in applications.contains { $0.matches(app) } }) { throw BrewError.applicationRunning(open.name) }
                    return try await operation()
                }
                group.addTask {
                    for await name in events { throw BrewError.applicationOpened(name) }
                    throw CancellationError()
                }
                defer { group.cancelAll() }
                return try await group.next()!
            }
            await monitor.stop(); return result
        } catch { await monitor.stop(); throw error }
    }
}
