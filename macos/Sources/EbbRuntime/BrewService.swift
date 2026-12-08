import Darwin
import Foundation

/// Manages one selected Homebrew installation at a time, independently of scan/API data.
public actor BrewService {
    typealias Executor = @Sendable (String, [String], [String: String], Double) async throws -> OwnedProcessOutput
    typealias CaskExecutor = @Sendable (String, [String], [String: String], Double, [BrewApplication]) async throws -> OwnedProcessOutput
    private let locate: @Sendable () throws -> String
    private let authorize: @Sendable () throws -> Void
    private let discover: @Sendable () -> [BrewInstallation]
    private let execute: Executor
    private let environment: [String: String]
    private let checkConfiguration: @Sendable (String, String) throws -> Void
    private let identify: @Sendable (String) throws -> BrewInstallationIdentity
    private let executeCask: CaskExecutor
    private let runningApplications: @Sendable () async -> [BrewRunningApplication]
    private var running = false
    private var review: BrewReview?
    private var refreshedAt: [String: Date] = [:]
    private var boundExecutable: String?
    public init(environment source: [String: String] = ProcessInfo.processInfo.environment) {
        let demo = source["EBB_SANDBOX"] == "1"
        authorize = { if demo { throw BrewError.demo }; if getuid() == 0 || geteuid() == 0 { throw BrewError.root } }
        locate = BrewConfiguration.executable
        discover = BrewConfiguration.installations
        environment = BrewConfiguration.environment()
        checkConfiguration = BrewConfiguration.checkOverrides
        identify = BrewInstallationIdentity.read
        execute = { path, arguments, environment, timeout in
            let command = BrewConfiguration.command(path, arguments)
            return try await OwnedProcessRunner.run(executable: command.executable, arguments: command.arguments, environment: environment, timeout: timeout)
        }
        executeCask = { path, arguments, environment, timeout, applications in
            let command = BrewConfiguration.command(path, arguments)
            return try await BrewCaskExecution.run(command.executable, command.arguments, environment, timeout, applications)
        }
        runningApplications = { await BrewRunningApplications.snapshot() }
    }
    init(executable: String, home: String, execute: @escaping Executor, checkConfiguration: @escaping @Sendable (String, String) throws -> Void = { _, _ in }, identify: @escaping @Sendable (String) throws -> BrewInstallationIdentity = { BrewInstallationIdentity(path: $0, device: 0, inode: 1, size: 0, seconds: 0, nanoseconds: 0) }, executeCask: CaskExecutor? = nil, runningApplications: @escaping @Sendable () async -> [BrewRunningApplication] = { [] }, installations: @escaping @Sendable () -> [BrewInstallation] = { [] }) {
        locate = { executable }; environment = BrewConfiguration.environment(home: home); self.execute = execute; self.checkConfiguration = checkConfiguration
        authorize = {}; discover = installations
        self.identify = identify
        self.executeCask = executeCask ?? { path, arguments, environment, timeout, _ in try await execute(path, arguments, environment, timeout) }
        self.runningApplications = runningApplications
    }

    public func installations() -> [BrewInstallation] {
        guard (try? authorize()) != nil else { return [] }
        return discover()
    }

    public func selectInstallation(_ installation: BrewInstallation) throws {
        guard !running else { throw BrewError.busy }
        try Task.checkCancellation()
        try authorize()
        guard discover().contains(installation) else { throw BrewError.installationUnavailable(installation) }
        try checkConfiguration(installation.executable, environment["HOME"]!)
        boundExecutable = installation.executable
        review = nil
    }
    public func inventory() async throws -> BrewInventory {
        guard !running else { throw BrewError.busy }; running = true; defer { running = false }
        let executable = try setup()
        return try await read(executable)
    }
    public func prepare(package: BrewPackage?) async throws -> BrewReview {
        guard !running else { throw BrewError.busy }; running = true; defer { running = false }
        review = nil
        let executable = try setup()
        if let package, !package.canUpgrade { throw BrewError.unsupportedPackage }
        let applications = try BrewApplicationReader.read(package?.cask?.applicationPaths ?? [])
        try Task.checkCancellation()
        let value = BrewReview(executable: executable, package: package, applications: applications, installation: try identify(executable)); review = value; return value
    }
    /// New management operations read the installed recipe before presenting their review.
    public func prepare(_ operation: BrewPackageOperation, for package: BrewPackage) async throws -> BrewReview {
        if operation == .upgrade { return try await prepare(package: package) }
        guard !running else { throw BrewError.busy }; running = true; defer { running = false }
        review = nil
        let executable = try setup(), installation = try identify(executable)
        let current = try await readPackage(executable, package: package)
        guard current == package,
              package.metadataDigest != nil else { throw BrewError.staleReview }
        guard supports(operation, package: package) else { throw BrewError.unsupportedManagement }
        let action: BrewReviewAction
        switch operation {
        case .upgrade: action = .upgrade(package)
        case .pin: action = .pin(package)
        case .unpin: action = .unpin(package)
        case .remove: action = .remove(package, try await removalAssessment(executable, package: package))
        }
        let applications = operation == .remove ? try BrewApplicationReader.read(package.cask?.applicationPaths ?? []) : []
        try Task.checkCancellation()
        guard try identify(executable) == installation else { throw BrewError.staleReview }
        let value = BrewReview(executable: executable, action: action, applications: applications, installation: installation)
        review = value
        return value
    }
    public func perform(_ reviewed: BrewReview, progress: @Sendable (BrewExecutionPhase) async -> Void = { _ in }) async throws -> BrewInventory {
        let result = try await performAndReadInventory(reviewed, progress: progress)
        if let package = reviewed.package {
            let observed = result.packages.first { $0.id == package.id }
            switch reviewed.action {
            case .pin: guard observed?.pinned == true else { throw BrewError.outcomeUnconfirmed }
            case .unpin: guard observed?.pinned == false else { throw BrewError.outcomeUnconfirmed }
            case .remove: guard observed == nil else { throw BrewError.outcomeUnconfirmed }
            default: break
            }
        }
        return result
    }

    /// Performs the approved command and reads its installed inventory. The
    /// returned inventory is an observation, independent of the desired effect.
    public func performAndReadInventory(_ reviewed: BrewReview,
        progress: @Sendable (BrewExecutionPhase) async -> Void = { _ in }) async throws -> BrewInventory {
        guard !running else { throw BrewError.busy }
        guard review == reviewed, reviewed.expiresAt > Date(), reviewed.action.canPerform else { throw BrewError.staleReview }
        review = nil; running = true; defer { running = false }
        await progress(.validating)
        let executable = try setup()
        try revalidateInstallation(reviewed, executable: executable)
        if let package = reviewed.package, let operation = reviewed.action.operation {
            let current: BrewPackage?
            if operation == .upgrade {
                let kind = package.kind == .formula ? "--formula" : "--cask"
                let output = try await command(executable, arguments: ["info", "--json=v2", "--installed", kind], timeout: 120)
                do { current = try BrewMetadataFingerprint.installedPackage(in: output.output, matching: package) }
                catch { throw BrewError.invalidInventory }
            } else {
                current = try await readPackage(executable, package: package)
            }
            guard current == package,
                  supports(operation, package: package), BrewInventoryDocument.validToken(package.token) else { throw BrewError.staleReview }
            if case .remove(_, let assessment) = reviewed.action {
                guard try await removalAssessment(executable, package: package) == assessment,
                      try await readPackage(executable, package: package) == package else { throw BrewError.staleReview }
            }
            try revalidateInstallation(reviewed, executable: executable)
            let arguments: [String]
            switch operation {
            case .upgrade: arguments = package.kind == .cask ? ["upgrade", "--cask", "--no-quit", "--require-sha", package.token] : ["upgrade", "--formula", package.token]
            case .pin: arguments = ["pin", package.kind == .formula ? "--formula" : "--cask", package.token]
            case .unpin: arguments = ["unpin", package.kind == .formula ? "--formula" : "--cask", package.token]
            case .remove: arguments = BrewRemovalPreview.arguments(package, dryRun: false)
            }
            if package.kind == .cask && (operation == .upgrade || operation == .remove) {
                let applications = try BrewApplicationReader.read(package.cask?.applicationPaths ?? [])
                guard applications == reviewed.applications else { throw BrewError.staleReview }
                let active = await runningApplications()
                if let open = active.first(where: { app in applications.contains { $0.matches(app) } }) { throw BrewError.applicationRunning(open.name) }
                await progress(.applying)
                try revalidateInstallation(reviewed, executable: executable)
                try checkConfiguration(executable, environment["HOME"]!)
                let result = try await executeCask(executable, arguments, environment, 1800, applications)
                try validate(result)
            } else {
                await progress(.applying)
                try revalidateInstallation(reviewed, executable: executable)
                _ = try await command(executable, arguments: arguments, timeout: operation == .upgrade || operation == .remove ? 1800 : 120)
            }
        } else {
            await progress(.applying)
            try revalidateInstallation(reviewed, executable: executable)
            _ = try await command(executable, arguments: ["update"], timeout: 300)
            refreshedAt[executable] = Date()
        }
        await progress(.checkingInventory)
        do { return try await read(executable) }
        catch is CancellationError { throw CancellationError() }
        catch { throw BrewError.followUpFailed(error.localizedDescription) }
    }
    private func supports(_ operation: BrewPackageOperation, package: BrewPackage) -> Bool {
        switch operation {
        case .upgrade: package.canUpgrade
        case .pin: package.canPin
        case .unpin: package.canUnpin
        case .remove: package.canRemove
        }
    }
    private func revalidateInstallation(_ reviewed: BrewReview, executable: String) throws {
        try Task.checkCancellation()
        guard reviewed.expiresAt > Date(), executable == reviewed.executable,
              try identify(executable) == reviewed.installation else { throw BrewError.staleReview }
    }
    private func removalAssessment(_ executable: String, package: BrewPackage) async throws -> BrewRemovalAssessment {
        if package.kind == .formula {
            // Includes installed cask dependents; declared/build-time dependencies are not blockers.
            let uses = try await command(executable, arguments: ["uses", "--installed", "--recursive", package.token], timeout: 120)
            let dependents = try BrewRemovalPreview.dependents(uses.output)
            if !dependents.isEmpty { return .blocked(dependents: dependents) }
        }
        let result = try await command(executable, arguments: BrewRemovalPreview.arguments(package, dryRun: true), timeout: 120)
        return .ready(preview: try BrewRemovalPreview.text(result))
    }
    private func setup() throws -> String {
        try Task.checkCancellation()
        try authorize()
        let executable = try boundExecutable ?? locate()
        if let installation = BrewInstallation(executable: executable), !discover().contains(installation) {
            throw BrewError.installationUnavailable(installation)
        }
        try checkConfiguration(executable, environment["HOME"]!)
        boundExecutable = executable
        return executable
    }
    private func read(_ executable: String) async throws -> BrewInventory {
        let installation = try identify(executable)
        let output = try await command(executable, arguments: ["info", "--json=v2", "--installed"], timeout: 120)
        guard try identify(executable) == installation else { throw BrewError.staleReview }
        return try BrewInventory.decode(output.output, executable: executable, catalogRefreshedAt: refreshedAt[executable])
    }
    private func readPackage(_ executable: String, package: BrewPackage) async throws -> BrewPackage? {
        let arguments = ["info", "--json=v2", package.kind == .formula ? "--formula" : "--cask", package.token]
        let output = try await command(executable, arguments: arguments, timeout: 120)
        return try BrewInventory.decode(output.output, executable: executable).packages.first { $0.id == package.id }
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
