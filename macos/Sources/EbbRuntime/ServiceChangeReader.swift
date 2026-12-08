import EbbCore
import Darwin
import Foundation

public actor ServiceChangeReader {
    private let environment: [String: String]

    public init(environment: [String: String] = ProcessInfo.processInfo.environment) { self.environment = environment }

    public func read(id: String) throws -> ServiceChange? {
        let change = try latest()
        return change?.id == id ? change : nil
    }

    public func latest() throws -> ServiceChange? {
        let paths = try EnginePaths.resolve(environment: environment)
        let file = paths.stateDirectory.appendingPathComponent("service-change.json")
        guard let data = try readBounded(file) else { return nil }
        let change = try JSONDecoder().decode(ServiceChange.self, from: data)
        guard !change.isFinished else { return change }
        let lock = paths.stateDirectory.appendingPathComponent("service-transition.lock")
        let fd = Darwin.open(lock.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return change }
        defer { Darwin.close(fd) }
        var opened = stat()
        var named = stat()
        guard fstat(fd, &opened) == 0, lstat(lock.path, &named) == 0,
              opened.st_dev == named.st_dev, opened.st_ino == named.st_ino,
              opened.st_mode & S_IFMT == S_IFREG, opened.st_uid == geteuid(),
              opened.st_mode & 0o077 == 0, flock(fd, LOCK_SH | LOCK_NB) == 0 else { return change }
        // Re-read under ownership; a preceding controller may just have finished.
        guard let currentData = try readBounded(file) else { return nil }
        let current = try JSONDecoder().decode(ServiceChange.self, from: currentData)
        guard !current.isFinished else { return current }
        return current.interrupted(recovery: FileManager.default.fileExists(atPath: paths.stateDirectory.appendingPathComponent("service-change-backup.json").path))
    }

    private func readBounded(_ file: URL) throws -> Data? {
        let handle: FileHandle
        do { handle = try FileHandle(forReadingFrom: file) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile { return nil }
        defer { try? handle.close() }
        let data = try handle.read(upToCount: 65_537) ?? Data()
        guard data.count <= 65_536 else { throw failure("Background service status is too large.") }
        return data
    }

    public func enginePID() throws -> Int? {
        let paths = try EnginePaths.resolve(environment: environment)
        guard let data = try readBounded(paths.serverRecord) else { return nil }
        let record = try JSONDecoder().decode(EngineServerRecord.self, from: data)
        return record.isValid ? record.pid : nil
    }

    private func failure(_ message: String) -> NSError { NSError(domain: "EbbServiceChange", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
}
