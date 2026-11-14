import Darwin
import Foundation

/// Manages this Mac's standard Homebrew installation, independently of scan/API data.
public actor BrewService {
    typealias Executor = @Sendable (String, [String], [String: String], Double) async throws -> OwnedProcessOutput
    typealias CaskExecutor = @Sendable (String, [String], [String: String], Double, [BrewApplication]) async throws -> OwnedProcessOutput
    private let locate: @Sendable () throws -> String
    private let execute: Executor
    private let environment: [String: String]
    private let checkConfiguration: @Sendable (String, String) throws -> Void
    private let identify: @Sendable (String) throws -> BrewInstallationIdentity
    private let executeCask: CaskExecutor
    private let runningApplications: @Sendable () async -> [BrewRunningApplication]
    private var running = false
    private var review: BrewReview?
    private var refreshedAt: Date?
    public init(environment source: [String: String] = ProcessInfo.processInfo.environment) {
        let demo = source["EBB_SANDBOX"] == "1"
        locate = { if demo { throw BrewError.demo }; if getuid() == 0 || geteuid() == 0 { throw BrewError.root }; return try BrewConfiguration.executable() }
        environment = BrewConfiguration.environment()
        checkConfiguration = BrewConfiguration.checkOverrides
        identify = BrewInstallationIdentity.read
        execute = { try await OwnedProcessRunner.run(executable: $0, arguments: $1, environment: $2, timeout: $3) }
        executeCask = BrewCaskExecution.run
        runningApplications = { await BrewRunningApplications.snapshot() }
    }
    init(executable: String, home: String, execute: @escaping Executor, checkConfiguration: @escaping @Sendable (String, String) throws -> Void = { _, _ in }, identify: @escaping @Sendable (String) throws -> BrewInstallationIdentity = { BrewInstallationIdentity(path: $0, device: 0, inode: 1, size: 0, seconds: 0, nanoseconds: 0) }, executeCask: CaskExecutor? = nil, runningApplications: @escaping @Sendable () async -> [BrewRunningApplication] = { [] }) {
        locate = { executable }; environment = BrewConfiguration.environment(home: home); self.execute = execute; self.checkConfiguration = checkConfiguration
        self.identify = identify
        self.executeCask = executeCask ?? { path, arguments, environment, timeout, _ in try await execute(path, arguments, environment, timeout) }
        self.runningApplications = runningApplications
    }
    public func inventory() async throws -> BrewInventory {
        guard !running else { throw BrewError.busy }; running = true; defer { running = false }
        let executable = try setup()
        return try await read(executable)
    }
    public func prepare(package: BrewPackage?) async throws -> BrewReview {
        guard !running else { throw BrewError.busy }; running = true; defer { running = false }
        let executable = try setup()
        if let package, !package.canUpgrade { throw BrewError.unsupportedPackage }
        let applications = try BrewApplicationReader.read(package?.cask?.applicationPaths ?? [])
        try Task.checkCancellation()
        let value = BrewReview(executable: executable, package: package, applications: applications, installation: try identify(executable)); review = value; return value
    }
    public func perform(_ reviewed: BrewReview) async throws -> BrewInventory {
        guard !running else { throw BrewError.busy }
        guard review == reviewed, reviewed.expiresAt > Date() else { throw BrewError.staleReview }
        review = nil; running = true; defer { running = false }
        let executable = try setup()
        guard executable == reviewed.executable, try identify(executable) == reviewed.installation else { throw BrewError.staleReview }
        if let package = reviewed.package {
            let current = try await read(executable)
            guard current.packages.first(where: { $0.id == package.id }) == package, package.canUpgrade, BrewInventoryDocument.validToken(package.token) else { throw BrewError.staleReview }
            try Task.checkCancellation()
            guard try identify(executable) == reviewed.installation else { throw BrewError.staleReview }
            if package.kind == .cask {
                let applications = try BrewApplicationReader.read(package.cask?.applicationPaths ?? [])
                guard applications == reviewed.applications else { throw BrewError.staleReview }
                let active = await runningApplications()
                try Task.checkCancellation()
                if let open = active.first(where: { app in applications.contains { $0.matches(app) } }) { throw BrewError.applicationRunning(open.name) }
                try checkConfiguration(executable, environment["HOME"]!)
                let result = try await executeCask(executable, ["upgrade", "--cask", "--no-quit", "--require-sha", package.token], environment, 1800, applications)
                try validate(result)
            } else {
                _ = try await command(executable, arguments: ["upgrade", "--formula", package.token], timeout: 1800)
            }
        } else {
            _ = try await command(executable, arguments: ["update"], timeout: 300)
            refreshedAt = Date()
        }
        do { return try await read(executable) }
        catch is CancellationError { throw CancellationError() }
        catch { throw BrewError.followUpFailed(error.localizedDescription) }
    }
    private func setup() throws -> String {
        try Task.checkCancellation()
        let executable = try locate()
        try checkConfiguration(executable, environment["HOME"]!)
        return executable
    }
    private func read(_ executable: String) async throws -> BrewInventory {
        let output = try await command(executable, arguments: ["info", "--json=v2", "--installed"], timeout: 120)
        return try BrewInventory.decode(output.output, executable: executable, catalogRefreshedAt: refreshedAt)
    }
    private func command(_ executable: String, arguments: [String], timeout: Double) async throws -> OwnedProcessOutput {
        try Task.checkCancellation()
        try checkConfiguration(executable, environment["HOME"]!)
        let output = try await execute(executable, arguments, environment, timeout)
        try validate(output)
        return output
    }
    private func validate(_ output: OwnedProcessOutput) throws {
        try Task.checkCancellation()
        guard output.status == 0 else {
            let detail = (output.diagnostic.isEmpty ? String(decoding: output.output.suffix(8192), as: UTF8.self) : String(output.diagnostic.suffix(8192)))
            throw BrewError.commandFailed(output.status, detail)
        }
    }
}
