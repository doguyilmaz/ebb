import EbbCore
import Foundation

@MainActor
public final class EngineLauncher {
    public private(set) var ownership: EngineOwnership = .none

    private let bundleURL: URL
    private let environment: [String: String]
    private let fileManager: FileManager
    private var connection: EbbClient?
    private var launchHandle: EngineLaunchHandle?

    public init(
        bundleURL: URL = Bundle.main.bundleURL,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.bundleURL = bundleURL
        self.environment = environment
        self.fileManager = .default
    }

    public static var usesDesktopHelper: Bool {
        Bundle.main.object(forInfoDictionaryKey: "EbbDesktopEngine") as? Bool == true
    }

    nonisolated static func usesDesktopHelper(in bundleURL: URL) -> Bool {
        Bundle(url: bundleURL)?.object(forInfoDictionaryKey: "EbbDesktopEngine") as? Bool == true
    }

    public func connect() async throws -> EbbClient {
        let paths = try EnginePaths.resolve(environment: environment, fileManager: fileManager)

        if let handle = launchHandle {
            if handle.process.isRunning {
                guard !handle.terminationRequested else { throw EngineLauncherError.processStopping }
                return try await connectToStartedEngine(paths: paths, handle: handle)
            }
            finish(handle)
        }

        if let existing = try await connectToExisting(paths: paths) {
            connection = existing
            ownership = .reusedExisting
            return existing
        }

        let handle = try launch(paths: paths)
        launchHandle = handle
        ownership = .launchedByApp
        do {
            return try await connectToStartedEngine(paths: paths, handle: handle)
        } catch {
            await stop()
            throw error
        }
    }

    public func stop() async {
        connection = nil
        guard let handle = launchHandle else {
            ownership = .none
            return
        }

        if handle.process.isRunning {
            if launchHandle?.terminationRequested != true {
                launchHandle?.terminationRequested = true
                handle.process.terminate()
            }
            let deadline = Date().addingTimeInterval(2)
            while handle.process.isRunning && Date() < deadline {
                if Task.isCancelled { break }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }

        guard !handle.process.isRunning else {
            // Never force-kill an engine. A cleanup operation may still be
            // writing its result; the process remains owned until it exits.
            return
        }
        finish(handle)
    }

    private func readServerRecord(paths: EnginePaths) throws -> EngineServerRecord? {
        let record: EngineServerRecord
        do {
            let data = try Data(contentsOf: paths.serverRecord)
            record = try JSONDecoder().decode(EngineServerRecord.self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        } catch {
            throw EngineLauncherError.invalidServerRecord
        }
        guard record.isValid else {
            throw EngineLauncherError.invalidServerRecord
        }
        return record
    }

    private func connectToExisting(paths: EnginePaths, excludingPID: Int? = nil, deadline: Date = Date().addingTimeInterval(10)) async throws -> EbbClient? {
        guard let record = try readServerRecord(paths: paths) else { return nil }
        guard record.pid != excludingPID else { return nil }
        guard EngineProcessIdentity.isAlive(pid: record.pid) else {
            return nil
        }
        guard EngineProcessIdentity.isEbb(pid: record.pid) else {
            throw EngineLauncherError.serverProcessNotEbb
        }

        if record.desktop == true { return try await desktopClient(record, paths: paths) }
        do {
            try await waitForHealth(port: record.port, process: nil, deadline: deadline)
        } catch EngineLauncherError.readinessTimedOut {
            if !EngineProcessIdentity.isAlive(pid: record.pid) {
                return nil
            }
            throw EngineLauncherError.serverNotReady
        } catch EngineLauncherError.serverNotReady {
            throw EngineLauncherError.serverNotReady
        }
        guard try readServerRecord(paths: paths) == record, EngineProcessIdentity.isAlive(pid: record.pid) else { return nil }
        let token = try readToken(at: paths.token)
        return try EbbClient(baseURL: Self.baseURL(port: record.port), token: token)
    }

    private func desktopClient(_ record: EngineServerRecord, paths: EnginePaths) async throws -> EbbClient {
        guard let instance = record.instance else { throw EngineLauncherError.invalidServerRecord }
        let client = try EbbClient(desktopInstance: instance, pid: record.pid, token: readToken(at: paths.token))
        let health: Health = try await client.get("/health", timeout: 1)
        guard health.ok, health.allowed, try readServerRecord(paths: paths) == record else {
            throw EngineLauncherError.serverNotReady
        }
        return client
    }

    private func connectToStartedEngine(paths: EnginePaths, handle: EngineLaunchHandle) async throws -> EbbClient {
        let deadline = Date().addingTimeInterval(10)
        var retryDelay: UInt64 = 20_000_000
        while Date() < deadline {
            try Task.checkCancellation()
            let observed = handle.signal.observed
            let record = try readServerRecord(paths: paths)
            if let record, record.pid != Int(handle.process.processIdentifier),
               let existing = try await connectToExisting(paths: paths, excludingPID: Int(handle.process.processIdentifier), deadline: deadline) {
                // A concurrent app won bootstrap. Stop only our losing child;
                // its healthy endpoint must never be labelled as our process.
                await stop()
                guard launchHandle == nil else { throw EngineLauncherError.processStopping }
                connection = existing
                ownership = .reusedExisting
                return existing
            }
            if handle.process.isRunning {
                if record?.belongsTo(pid: Int(handle.process.processIdentifier), port: paths.port) == true {
                    if let record, record.desktop == true {
                        let client = try await desktopClient(record, paths: paths)
                        connection = client
                        ownership = .launchedByApp
                        return client
                    }
                    var healthy = false
                    do {
                        let health = try await fetchHealth(port: paths.port)
                        healthy = health.ok && health.port == paths.port
                    } catch is CancellationError { throw CancellationError() }
                    catch { /* The owning server may still be starting. */ }
                    if healthy, handle.process.isRunning, try readServerRecord(paths: paths) == record {
                        let token = try readToken(at: paths.token)
                        let client = try EbbClient(baseURL: Self.baseURL(port: paths.port), token: token)
                        connection = client
                        ownership = .launchedByApp
                        return client
                    }
                }
            } else if ![0, 75].contains(handle.process.terminationStatus) {
                throw processError(handle.process)
            }
            // Exit 75 means a cooperating engine owns startup; exit 0 may be
            // `serve` discovering that owner. Wait for its record, never relaunch.
            try await handle.signal.pause(nanoseconds: retryDelay, after: observed)
            retryDelay = min(100_000_000, retryDelay * 2)
        }
        throw EngineLauncherError.readinessTimedOut
    }

    private func launch(paths: EnginePaths) throws -> EngineLaunchHandle {
        let helper = try EnginePaths.helperURL(bundleURL: bundleURL, fileManager: fileManager)
        let process = Process()
        process.executableURL = helper
        process.arguments = Self.usesDesktopHelper(in: bundleURL) ? ["desktop"] : ["serve", "--port", String(paths.port)]
        var launchEnvironment = environment
        launchEnvironment["EBB_NATIVE_READY_NOTIFY"] = "1"
        process.environment = launchEnvironment
        let stdout = Pipe()
        process.standardOutput = stdout

        let stderrURL = fileManager.temporaryDirectory
            .appendingPathComponent("ebb-engine-\(UUID().uuidString).stderr")
        guard fileManager.createFile(atPath: stderrURL.path, contents: nil) else {
            throw EngineLauncherError.launchFailed("could not create a temporary error log")
        }
        let stderrHandle: FileHandle
        do {
            stderrHandle = try FileHandle(forWritingTo: stderrURL)
        } catch {
            try? fileManager.removeItem(at: stderrURL)
            throw EngineLauncherError.launchFailed(error.localizedDescription)
        }
        process.standardError = stderrHandle
        do {
            try process.run()
        } catch {
            try? stderrHandle.close()
            try? fileManager.removeItem(at: stderrURL)
            throw EngineLauncherError.launchFailed(error.localizedDescription)
        }
        try? stdout.fileHandleForWriting.close()
        let signal = EngineLaunchSignal(reader: stdout.fileHandleForReading)
        return EngineLaunchHandle(process: process, stderrURL: stderrURL, stderrHandle: stderrHandle, signal: signal)
    }

    private func waitForHealth(port: Int, process: Process?, deadline: Date) async throws {
        while Date() < deadline {
            try Task.checkCancellation()
            if let process, !process.isRunning {
                throw processError(process)
            }
            do {
                let health = try await fetchHealth(port: port)
                guard health.ok, health.port == port else {
                    throw EngineLauncherError.serverNotReady
                }
                return
            } catch is CancellationError {
                throw CancellationError()
            } catch EngineLauncherError.serverNotReady {
                // A listener may be present before the server has completed
                // its own initialization. Keep the bounded startup wait.
            } catch {
                // Connection refusal and an incomplete response are expected
                // while a newly launched engine is coming up.
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        throw EngineLauncherError.readinessTimedOut
    }

    private func fetchHealth(port: Int) async throws -> EngineHealth {
        var request = URLRequest(url: Self.healthURL(port: port))
        request.httpMethod = "GET"
        request.timeoutInterval = 1
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            throw EngineLauncherError.serverNotReady
        }
        return try JSONDecoder().decode(EngineHealth.self, from: data)
    }

    private func readToken(at url: URL) throws -> String {
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else {
            throw EngineLauncherError.tokenMissing
        }
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard token.count >= 32,
              token.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            throw EngineLauncherError.tokenMissing
        }
        return token
    }

    private func processError(_ process: Process) -> EngineLauncherError {
        let details: String?
        if let handle = launchHandle {
            try? handle.stderrHandle.synchronize()
            if let data = readStderrTail(from: handle.stderrURL), !data.isEmpty {
                let text = String(decoding: data.suffix(4_096), as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                details = text.isEmpty ? nil : text
            } else {
                details = nil
            }
        } else {
            details = nil
        }
        return .processExited(process.terminationStatus, details)
    }

    private func readStderrTail(from url: URL) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        do {
            let end = try handle.seekToEnd()
            let start = end > 4_096 ? end - 4_096 : 0
            try handle.seek(toOffset: start)
            return try handle.readToEnd() ?? Data()
        } catch {
            return nil
        }
    }

    private func finish(_ handle: EngineLaunchHandle) {
        handle.signal.stop()
        try? handle.stderrHandle.close()
        try? fileManager.removeItem(at: handle.stderrURL)
        if launchHandle?.process === handle.process {
            launchHandle = nil
            ownership = .none
        }
    }

    private static func baseURL(port: Int) -> URL {
        URL(string: "http://127.0.0.1:\(port)/api/v1")!
    }

    private static func healthURL(port: Int) -> URL {
        URL(string: "http://127.0.0.1:\(port)/api/v1/health")!
    }
}
