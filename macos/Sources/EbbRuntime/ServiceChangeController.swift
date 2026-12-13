import EbbCore
import Darwin
import Foundation

/// Starts the bundled helper's short handshake. The helper detaches the actual
/// controller, so closing a pane or losing HTTP never kills a service change.
public actor ServiceChangeController {
    private struct Running {
        let id: UUID
        let process: Process
        let output: URL
        let errors: URL
        let handles: [FileHandle]
        let completion: CheckedContinuation<Data, Error>
        var deadline: Task<Void, Never>?
        var escalation: Task<Void, Never>?
        var stop: Error?
    }
    private let bundleURL: URL
    private let environment: [String: String]
    private let handshakeTimeout: TimeInterval
    private let reviewTimeout: TimeInterval
    private var active: Running?

    public init(bundleURL: URL = Bundle.main.bundleURL,
                environment: [String: String] = ProcessInfo.processInfo.environment,
                handshakeTimeout: TimeInterval = 5, reviewTimeout: TimeInterval = 12) {
        self.bundleURL = bundleURL
        self.environment = environment
        self.handshakeTimeout = max(0.05, min(handshakeTimeout, 5))
        self.reviewTimeout = max(0.05, min(reviewTimeout, 15))
    }

    public func review(_ action: ServiceAction) async throws -> ServiceReview {
        if environment["EBB_SANDBOX"] == "1" { return ServiceReview(action: action.rawValue, available: false, reason: "sample-workspace", message: "Service changes are unavailable in the sample workspace.") }
        let data = try await run(arguments: ["daemon", "review", action.rawValue], timeout: reviewTimeout)
        let review = try JSONDecoder().decode(ServiceReview.self, from: data)
        guard review.action == action.rawValue, !review.message.isEmpty,
              !review.available || Self.validReviewToken(review.token) else { throw ServiceChangeLaunchError.invalidResponse }
        return review
    }

    public func status() async throws -> DaemonState {
        if EngineLauncher.usesDesktopHelper(in: bundleURL) {
            return DaemonState(supported: false, installed: false, running: false)
        }
        if environment["EBB_SANDBOX"] == "1" { return DaemonState(supported: true, installed: false, running: false) }
        return try JSONDecoder().decode(DaemonState.self, from: await run(arguments: ["daemon", "status", "--json"], timeout: reviewTimeout))
    }

    public func start(_ action: ServiceAction, expectedReview: String? = nil) async throws -> ServiceChange {
        if let expectedReview, !Self.validReviewToken(expectedReview) { throw ServiceChangeLaunchError.invalidResponse }
        var arguments = ["daemon", "change", action.rawValue]
        if let expectedReview { arguments += ["--expected-review", expectedReview] }
        let data = try await run(arguments: arguments, timeout: handshakeTimeout)
        let change = try JSONDecoder().decode(ServiceChange.self, from: data)
        guard !change.id.isEmpty, change.phase == "queued", change.action == action.rawValue else { throw ServiceChangeLaunchError.invalidResponse }
        return change
    }

    private static func validReviewToken(_ token: String?) -> Bool {
        guard let token, token.utf8.count == 64 else { return false }
        return token.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private func run(arguments: [String], timeout: TimeInterval) async throws -> Data {
        guard active == nil else { throw ServiceChangeLaunchError.busy }
        guard environment["EBB_SANDBOX"] != "1" else { throw ServiceChangeLaunchError.sampleWorkspace }
        _ = try EnginePaths.resolve(environment: environment)
        let helper = try EnginePaths.helperURL(bundleURL: bundleURL)
        let id = UUID()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { completion in
                launch(arguments, helper: helper, id: id, timeout: timeout, completion: completion)
            }
        } onCancel: {
            Task { await self.stop(id: id, error: CancellationError()) }
        }
    }

    private func launch(_ arguments: [String], helper: URL, id: UUID, timeout: TimeInterval,
                        completion: CheckedContinuation<Data, Error>) {
        let directory = FileManager.default.temporaryDirectory
        let output = directory.appendingPathComponent("ebb-service-start-\(id).json")
        let errors = directory.appendingPathComponent("ebb-service-start-\(id).stderr")
        var handles: [FileHandle] = []
        do {
            for url in [output, errors] {
                guard FileManager.default.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
                    throw ServiceChangeLaunchError.failed("Could not create the service controller log.")
                }
                handles.append(try FileHandle(forWritingTo: url))
            }
            let process = Process()
            process.executableURL = helper
            process.arguments = arguments
            process.environment = environment
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = handles[0]
            process.standardError = handles[1]
            process.terminationHandler = { [weak self] child in
                let succeeded = child.terminationReason == .exit && child.terminationStatus == 0
                Task { await self?.finished(id: id, succeeded: succeeded) }
            }
            active = Running(id: id, process: process, output: output, errors: errors, handles: handles, completion: completion)
            do { try process.run() }
            catch { active = nil; process.terminationHandler = nil; throw error }
            active?.deadline = Task { [weak self, timeout] in
                do { try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000)) }
                catch { return }
                await self?.stop(id: id, error: ServiceChangeLaunchError.timedOut)
            }
        } catch {
            handles.forEach { try? $0.close() }
            for url in [output, errors] { try? FileManager.default.removeItem(at: url) }
            completion.resume(throwing: error)
        }
    }

    private func stop(id: UUID, error: Error) {
        guard var current = active, current.id == id, current.stop == nil else { return }
        current.stop = error
        current.deadline?.cancel()
        // Only the owned handshake is signalled; the detached worker survives.
        if current.process.isRunning { current.process.terminate() }
        current.escalation = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 1_000_000_000) }
            catch { return }
            await self?.forceStop(id: id)
        }
        active = current
    }

    private func forceStop(id: UUID) {
        guard let current = active, current.id == id, current.stop != nil, current.process.isRunning else { return }
        _ = Darwin.kill(current.process.processIdentifier, SIGKILL)
    }

    private func finished(id: UUID, succeeded: Bool) {
        guard let current = active, current.id == id else { return }
        current.deadline?.cancel()
        current.escalation?.cancel()
        current.process.terminationHandler = nil
        current.handles.forEach { try? $0.close() }
        active = nil
        defer { for url in [current.output, current.errors] { try? FileManager.default.removeItem(at: url) } }
        do {
            if let error = current.stop { throw error }
            if !succeeded {
                let message = String(decoding: try read(current.errors, limit: 4_096), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                throw ServiceChangeLaunchError.failed(message)
            }
            current.completion.resume(returning: try read(current.output, limit: 65_536))
        } catch { current.completion.resume(throwing: error) }
    }

    private func read(_ url: URL, limit: Int) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: limit + 1) ?? Data()
        guard data.count <= limit else { throw ServiceChangeLaunchError.invalidResponse }
        return data
    }
}
