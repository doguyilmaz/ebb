import Darwin
import EbbCore
import Foundation

public struct ApplicationInstallerDiscoveryResult: Sendable {
    public let apps: [ApplicationMetadata]
    public let checkedReceipts: Int
    public let totalReceipts: Int
    public let uncheckedPaths: Int
    public let checkedAt: Date
    public let isComplete: Bool

    public init(apps: [ApplicationMetadata], checkedReceipts: Int, totalReceipts: Int, uncheckedPaths: Int,
                checkedAt: Date, isComplete: Bool) {
        self.apps = apps; self.checkedReceipts = checkedReceipts; self.totalReceipts = totalReceipts
        self.uncheckedPaths = uncheckedPaths; self.checkedAt = checkedAt; self.isComplete = isComplete
    }
}

/// Finds live bundles from structured installer receipt paths. A result is a
/// suggestion for catalogue intake, with no use as a file relationship or proof.
public actor ApplicationInstallerDiscovery {
    private enum DiscoveryError: Error { case unavailable, malformed, deadline }

    private struct Package: Decodable {
        let id: String
        let volume: String
        let location: String
        enum CodingKeys: String, CodingKey { case id = "pkgid", volume, location = "install-location" }
    }

    private struct Observation: Sendable {
        let paths: Set<String>
        let complete: Bool
        static let empty = Observation(paths: [], complete: true)
        static let unreadable = Observation(paths: [], complete: false)
    }

    private let roots: [String]
    private let query: @Sendable ([String], Double, Int) async throws -> Data
    private static let pathLimit = 192

    public init() {
        roots = ["/opt", "/usr/local"]
        query = { arguments, timeout, limit in
            guard ProcessInfo.processInfo.environment["EBB_SANDBOX"] != "1" else { throw DiscoveryError.unavailable }
            let result = try await OwnedProcessRunner.run(executable: "/usr/sbin/pkgutil", arguments: arguments,
                environment: ["PATH": "/usr/bin:/bin", "LC_ALL": "C"], timeout: timeout, outputLimit: limit)
            guard result.status == 0 else { throw DiscoveryError.unavailable }
            return result.output
        }
    }

    init(roots: [String], query: @escaping @Sendable ([String], Double, Int) async throws -> Data) {
        self.roots = roots
        self.query = query
    }

    public func find(progress: @Sendable (Int, Int) async -> Void = { _, _ in }) async throws -> ApplicationInstallerDiscoveryResult {
        let deadline = Self.uptime + 12
        let data = try await read(["--pkgs-plist"], deadline: deadline, seconds: 2, limit: 262_144)
        let ids = Set(try PropertyListDecoder().decode([String].self, from: data).filter { !$0.lowercased().hasPrefix("com.apple.") })
        let packages = ids.filter(Self.isPackageID).sorted()
        await progress(0, ids.count)
        var checked = 0, attempted = 0
        var paths: Set<String> = []
        var complete = packages.count == ids.count
        try await withThrowingTaskGroup(of: Observation.self) { group in
            var remaining = packages.prefix(256).makeIterator()
            for _ in 0..<4 {
                guard let id = remaining.next() else { break }
                group.addTask { try await self.observe(id, deadline: deadline) }
            }
            while let observation = try await group.next() {
                try Task.checkCancellation()
                attempted += 1
                if observation.complete { checked += 1 }
                paths.formUnion(observation.paths)
                if paths.count > Self.pathLimit {
                    paths = Set(paths.sorted().prefix(Self.pathLimit))
                    complete = false
                }
                if let id = remaining.next(), Self.uptime < deadline {
                    group.addTask { try await self.observe(id, deadline: deadline) }
                }
                if attempted.isMultiple(of: 4) || attempted == ids.count { await progress(attempted, ids.count) }
            }
        }
        var apps: [ApplicationMetadata] = []
        var unchecked = 0
        for path in paths.sorted() {
            try Task.checkCancellation()
            guard Self.uptime < deadline else { complete = false; break }
            if let app = try? verifiedApp(at: path) { apps.append(app) } else { unchecked += 1 }
        }
        try Task.checkCancellation()
        apps.sort {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.path < $1.path : order == .orderedAscending
        }
        return .init(apps: apps, checkedReceipts: checked, totalReceipts: ids.count, uncheckedPaths: unchecked,
                     checkedAt: Date(), isComplete: complete && checked == ids.count)
    }

    private func verifiedApp(at path: String) throws -> ApplicationMetadata {
        guard roots.contains(where: { path.hasPrefix($0 + "/") }) else { throw DiscoveryError.malformed }
        let metadata = try LocalApplicationMetadata(path: path)
        let app = metadata.application
        guard let executable = app.executable, ArchitecturePath.validComponent(executable),
              !app.name.isEmpty, app.name.utf8.count <= 512,
              app.bundleId.utf8.count <= 255, (app.version?.utf8.count ?? 0) <= 128,
              [app.name, app.bundleId, app.version ?? ""].allSatisfy(Self.isReadable) else { throw DiscoveryError.malformed }
        let binary = try ArchitecturePath(path: path)
        try binary.append("Contents", directory: true)
        try binary.append("MacOS", directory: true)
        try binary.append(executable, directory: false)
        var executableInfo = stat()
        guard fstat(binary.descriptor, &executableInfo) == 0, executableInfo.st_mode & 0o111 != 0 else {
            throw DiscoveryError.malformed
        }
        try binary.validate()
        try metadata.validate()
        return app
    }

    private func observe(_ id: String, deadline: Double) async throws -> Observation {
        do {
            let info = try await read(["--pkg-info-plist", id], deadline: deadline, seconds: 1, limit: 65_536)
            let package = try PropertyListDecoder().decode(Package.self, from: info)
            guard package.id == id, package.volume == "/", let base = Self.installBase(package.location) else {
                return .unreadable
            }
            guard roots.contains(where: { base == $0 || base.hasPrefix($0 + "/") || $0.hasPrefix(base + "/") }) else {
                return .empty
            }
            let manifest = try await read(["--export-plist", id], deadline: deadline, seconds: 2, limit: 2_097_152)
            guard let plist = try PropertyListSerialization.propertyList(from: manifest, format: nil) as? [String: Any],
                  plist["pkgid"] as? String == id, plist["volume"] as? String == "/",
                  plist["install-location"] as? String == package.location,
                  let payload = plist["paths"] as? [String: Any] else { return .unreadable }
            var paths: Set<String> = []
            if let path = bundlePath(base) { paths.insert(path) }
            for key in payload.keys {
                try Task.checkCancellation()
                let relative = key.hasPrefix("./") ? key.dropFirst(2) : key[...]
                if let path = bundlePath(base + "/" + relative) { paths.insert(path) }
                if paths.count > Self.pathLimit {
                    return Observation(paths: Set(paths.sorted().prefix(Self.pathLimit)), complete: false)
                }
            }
            return Observation(paths: paths, complete: true)
        } catch {
            try Task.checkCancellation()
            if error is CancellationError { throw error }
            return .unreadable
        }
    }

    private func bundlePath(_ path: String) -> String? {
        guard path.utf8.count <= 4096, roots.contains(where: { path.hasPrefix($0 + "/") }) else { return nil }
        let components = path.dropFirst().split(separator: "/", omittingEmptySubsequences: false)
        guard let end = components.firstIndex(where: { $0.lowercased().hasSuffix(".app") }),
              components[...end].allSatisfy({ !$0.hasPrefix(".") }),
              components.allSatisfy({ ArchitecturePath.validComponent(String($0)) && Self.isReadable($0) }) else { return nil }
        return "/" + components[...end].joined(separator: "/")
    }

    private func read(_ arguments: [String], deadline: Double, seconds: Double, limit: Int) async throws -> Data {
        try Task.checkCancellation()
        let timeout = min(seconds, deadline - Self.uptime)
        guard timeout > 0 else { throw DiscoveryError.deadline }
        let data = try await query(arguments, timeout, limit)
        guard data.count <= limit else { throw DiscoveryError.malformed }
        return data
    }

    private static func installBase(_ location: String) -> String? {
        if location == "/" || location == "." || location.isEmpty { return "" }
        guard location.utf8.count <= 4096 else { return nil }
        let path = location.hasPrefix("/") ? location.dropFirst() : location[...]
        guard path.split(separator: "/", omittingEmptySubsequences: false).allSatisfy({
            ArchitecturePath.validComponent(String($0)) && isReadable($0)
        }) else { return nil }
        return "/" + path
    }

    private static func isPackageID(_ id: String) -> Bool {
        !id.isEmpty && !id.hasPrefix("-") && id.utf8.count <= 255 && id.utf8.allSatisfy {
            switch $0 {
            case 45, 46, 48...57, 65...90, 95, 97...122: true
            default: false
            }
        }
    }

    private static func isReadable(_ text: some StringProtocol) -> Bool {
        !text.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
    }

    private static var uptime: Double { ProcessInfo.processInfo.systemUptime }
}
