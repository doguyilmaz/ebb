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
        let completion: CheckedContinuation<ServiceChange, Error>
        var deadline: Task<Void, Never>?
        var escalation: Task<Void, Never>?
        var stop: Error?
    }
    private let bundleURL: URL
    private let environment: [String: String]
    private let handshakeTimeout: TimeInterval
    private var active: Running?

    public init(bundleURL: URL = Bundle.main.bundleURL,
                environment: [String: String] = ProcessInfo.processInfo.environment,
                handshakeTimeout: TimeInterval = 5) {
        self.bundleURL = bundleURL
        self.environment = environment
        self.handshakeTimeout = max(0.05, min(handshakeTimeout, 5))
    }

    public func start(_ action: ServiceAction) async throws -> ServiceChange {
        guard active == nil else { throw ServiceChangeLaunchError.busy }
        guard environment["EBB_SANDBOX"] != "1" else { throw ServiceChangeLaunchError.sampleWorkspace }
        _ = try EnginePaths.resolve(environment: environment)
        let helper = try EnginePaths.helperURL(bundleURL: bundleURL)
        let id = UUID()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { completion in
                launch(action, helper: helper, id: id, completion: completion)
            }
        } onCancel: {
            Task { await self.stop(id: id, error: CancellationError()) }
        }
    }

    private func launch(_ action: ServiceAction, helper: URL, id: UUID,
                        completion: CheckedContinuation<ServiceChange, Error>) {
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
            process.arguments = ["daemon", "change", action.rawValue]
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
            active?.deadline = Task { [weak self, handshakeTimeout] in
                do { try await Task.sleep(nanoseconds: UInt64(handshakeTimeout * 1_000_000_000)) }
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
            let change = try JSONDecoder().decode(ServiceChange.self, from: read(current.output, limit: 65_536))
            guard !change.id.isEmpty, change.phase == "queued" else { throw ServiceChangeLaunchError.invalidResponse }
            current.completion.resume(returning: change)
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
