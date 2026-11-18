import Darwin
import Foundation

/// Manages selected third-party GUI helpers in the current regular account.
/// No plist writes, system-domain commands, shell, sudo or force-kill requests.
public actor BackgroundControlService {
    typealias Executor = @Sendable (String, [String], [String: String], Double) async throws -> OwnedProcessOutput
    private let home: URL
    private let uid: UInt32
    private let executable: String
    private let agentDirectories: [URL]
    private let execute: Executor
    private let configurationCheck: @Sendable () throws -> Void
    private let environment: [String: String]
    private var running = false
    private var pending: BackgroundControlReview?

    public init(environment source: [String: String] = ProcessInfo.processInfo.environment) {
        home = FileManager.default.homeDirectoryForCurrentUser; uid = getuid(); executable = "/bin/launchctl"
        agentDirectories = [BackgroundItemScope.userAgents.directory(home: home), BackgroundItemScope.sharedAgents.directory(home: home)]
        let demo = source["EBB_SANDBOX"] == "1"
        configurationCheck = { if demo { throw BackgroundControlError.demo }; if getuid() == 0 || geteuid() != getuid() { throw BackgroundControlError.unavailable } }
        execute = { try await OwnedProcessRunner.run(executable: $0, arguments: $1, environment: $2, timeout: $3) }
        environment = Self.environment(home: home)
    }
    init(home: URL, uid: UInt32, executable: String = "/owned/launchctl", sharedAgents: URL? = nil, execute: @escaping Executor) {
        self.home = home; self.uid = uid; self.executable = executable; self.execute = execute
        agentDirectories = [BackgroundItemScope.userAgents.directory(home: home)] + (sharedAgents.map { [$0] } ?? [])
        configurationCheck = {}; environment = Self.environment(home: home)
    }
    public func check(_ item: BackgroundItem) async throws -> BackgroundLaunchState {
        guard !running else { throw BackgroundControlError.busy }; running = true; defer { running = false }
        try configurationCheck()
        let definition = try checkedDefinition(item)
        let state = try await read(definition)
        _ = try checkedDefinition(item, matching: definition)
        return state
    }
    public func prepare(_ action: BackgroundControlAction, for item: BackgroundItem) async throws -> BackgroundControlReview {
        guard !running else { throw BackgroundControlError.busy }; running = true; defer { running = false }
        pending = nil; try configurationCheck()
        let definition = try checkedDefinition(item)
        let before = try await read(definition)
        guard action == .pause ? before.loaded || before.startupAllowed : !before.loaded || !before.startupAllowed else { throw BackgroundControlError.unsupported }
        let proof: BackgroundControlProof = action == .pause ? .pause(definition) : .resume(definition, try BackgroundProgramIdentity.read(definition.program, uid: uid))
        try Task.checkCancellation()
        _ = try checkedDefinition(item, matching: definition)
        let value = BackgroundControlReview(item: item, proof: proof, before: before)
        pending = value; return value
    }
    public func perform(_ review: BackgroundControlReview) async throws -> BackgroundLaunchState {
        guard !running else { throw BackgroundControlError.busy }
        guard pending == review, review.expiresAt > Date() else { throw BackgroundControlError.staleReview }
        pending = nil; running = true; defer { running = false }
        try configurationCheck(); try revalidate(review)
        let before = try await read(review.definition)
        guard before.matches(review.before) else { throw BackgroundControlError.staleReview }
        var changed = false
        do {
            let target = domain + "/" + review.definition.label
            if review.action == .pause {
                if before.startupAllowed {
                    try revalidate(review)
                    try await mutate(["disable", target], stage: "pausing startup"); changed = true
                }
                let current = try await read(review.definition)
                if current.loaded {
                    try revalidate(review)
                    try await mutate(["bootout", target], stage: "unloading this helper"); changed = true
                }
            } else {
                if !before.startupAllowed {
                    try revalidate(review)
                    try await mutate(["enable", target], stage: "allowing startup"); changed = true
                }
                let current = try await read(review.definition)
                if !current.loaded {
                    try revalidate(review)
                    try await mutate(["bootstrap", domain, review.definition.path], stage: "loading this helper"); changed = true
                }
            }
            let after = try await read(review.definition)
            try revalidate(review)
            let confirmed = review.action == .pause ? !after.loaded && !after.startupAllowed : after.loaded && after.startupAllowed
            guard confirmed else { throw BackgroundControlError.outcomeUnconfirmed }
            return after
        } catch is CancellationError { throw CancellationError() }
        catch { if changed { throw BackgroundControlError.partialChange(error.localizedDescription) }; throw error }
    }
    private var domain: String { "gui/" + String(uid) }
    private func checkedDefinition(_ item: BackgroundItem, matching previous: BackgroundDefinition? = nil) throws -> BackgroundDefinition {
        let definition = try BackgroundDefinition.read(item, home: home, uid: uid)
        if let previous, definition != previous { throw BackgroundControlError.staleReview }
        try BackgroundAgentLabelCheck.verify(definition, directories: agentDirectories)
        guard try BackgroundDefinition.read(item, home: home, uid: uid) == definition else { throw BackgroundControlError.staleReview }
        return definition
    }
    private func revalidate(_ review: BackgroundControlReview) throws {
        try Task.checkCancellation(); try configurationCheck()
        guard review.expiresAt > Date() else { throw BackgroundControlError.staleReview }
        _ = try checkedDefinition(review.item, matching: review.definition)
        if case .resume(_, let target) = review.proof {
            guard try BackgroundProgramIdentity.read(review.definition.program, uid: uid) == target else { throw BackgroundControlError.staleReview }
        }
    }
    private func read(_ definition: BackgroundDefinition) async throws -> BackgroundLaunchState {
        try Task.checkCancellation()
        // Legacy manager/list output retains its documented representation.
        // Never infer a job's origin or running state from `launchctl print` diagnostics.
        let owner = try await request(["manageruid"]), name = try await request(["managername"])
        guard owner.status == 0, name.status == 0, owner.output.count < 64, name.output.count < 64,
              String(data: owner.output, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) == String(uid),
              String(data: name.output, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) == "Aqua" else { throw BackgroundControlError.unknownContext }
        let override = try await request(["print-disabled", domain])
        guard override.status == 0 else { throw BackgroundControlError.unknownState }
        let disabled = try BackgroundLaunchParser.disabled(override.output, label: definition.label) ?? definition.disabled
        let job = try await request(["list", definition.label])
        let registration = try BackgroundLaunchParser.registration(job, definition: definition)
        return BackgroundLaunchState(loaded: registration != nil, startupAllowed: !disabled, checkedAt: Date(), registration: registration)
    }
    private func request(_ arguments: [String]) async throws -> OwnedProcessOutput {
        try Task.checkCancellation(); try configurationCheck()
        let result: OwnedProcessOutput
        do { result = try await execute(executable, arguments, environment, 30) }
        catch is CancellationError { throw CancellationError() }
        catch let error as BrewError {
            switch error {
            case .timedOut: throw BackgroundControlError.timedOut
            case .outputLimit: throw BackgroundControlError.outputLimit
            case .processFailed(let code): throw BackgroundControlError.commandFailed("the helper request", code)
            default: throw BackgroundControlError.processUnavailable
            }
        }
        catch { throw BackgroundControlError.processUnavailable }
        try Task.checkCancellation(); return result
    }
    private func mutate(_ arguments: [String], stage: String) async throws {
        let output = try await request(arguments)
        guard output.status == 0 else { throw BackgroundControlError.commandFailed(stage, output.status) }
    }
    private static func environment(home: URL) -> [String: String] {
        ["HOME": home.path, "USER": NSUserName(), "LOGNAME": NSUserName(), "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "PWD": "/", "LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8"]
    }
}
