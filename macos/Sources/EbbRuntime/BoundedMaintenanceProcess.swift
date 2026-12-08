import Darwin
import Foundation

/// Owns one short-lived child. Completion waits for its termination callback,
/// including after timeout/cancellation, so another child cannot overlap it.
actor BoundedMaintenanceProcess {
    private enum StopReason { case cancelled, timeout }
    private struct Running {
        let id: UUID
        let process: Process
        let completion: CheckedContinuation<Void, Error>
        var deadline: Task<Void, Never>?
        var escalation: Task<Void, Never>?
        var stop: StopReason?
    }
    private var active: Running?

    func run(_ command: MaintenanceCommand) async throws {
        guard active == nil else { throw MaintenanceError.busy }
        let id = UUID()
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await withCheckedThrowingContinuation { completion in
                start(command, id: id, completion: completion)
            }
        } onCancel: {
            Task { await self.stop(id: id, reason: .cancelled) }
        }
    }

    private func start(_ command: MaintenanceCommand, id: UUID, completion: CheckedContinuation<Void, Error>) {
        guard FileManager.default.isExecutableFile(atPath: command.executable) else {
            completion.resume(throwing: MaintenanceError.unavailable)
            return
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command.executable)
        process.arguments = command.arguments
        // The closed task builds argv; folder paths are reviewed/revalidated. Discard output
        // instead of collecting unbounded data or leaving a pipe undrained.
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_US.UTF-8"]
        process.terminationHandler = { [weak self] child in
            let status = child.terminationStatus
            let normalExit = child.terminationReason == .exit
            Task { await self?.finished(id: id, status: status, normalExit: normalExit) }
        }
        active = Running(id: id, process: process, completion: completion)
        do { try process.run() }
        catch {
            active = nil
            process.terminationHandler = nil
            completion.resume(throwing: MaintenanceError.launchFailed)
            return
        }
        let budget = max(0.01, min(command.timeoutSeconds, 180))
        active?.deadline = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(budget * 1_000_000_000)) }
            catch { return }
            await self?.stop(id: id, reason: .timeout)
        }
    }

    private func stop(id: UUID, reason: StopReason) {
        guard var current = active, current.id == id, current.stop == nil else { return }
        current.stop = reason
        current.deadline?.cancel()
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
        // Only this owned, still-running child is signalled. Never kill by name
        // or stop Finder, quicklookd or another application's process.
        _ = Darwin.kill(current.process.processIdentifier, SIGKILL)
    }

    private func finished(id: UUID, status: Int32, normalExit: Bool) {
        guard let current = active, current.id == id else { return }
        current.deadline?.cancel()
        current.escalation?.cancel()
        current.process.terminationHandler = nil
        active = nil
        switch current.stop {
        case .cancelled: current.completion.resume(throwing: CancellationError())
        case .timeout: current.completion.resume(throwing: MaintenanceError.timedOut)
        case nil:
            if normalExit && status == 0 { current.completion.resume() }
            else { current.completion.resume(throwing: MaintenanceError.failed(status)) }
        }
    }
}
