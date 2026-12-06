import Darwin
import Foundation

public actor BackgroundInventory {
    private let environment: [String: String]
    public init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.environment = environment.filter { ["EBB_HOME", "EBB_SANDBOX", "EBB_PORT"].contains($0.key) }
    }

    public func scan() throws -> BackgroundInventorySnapshot {
        // Reuse the launcher's QA-home validation before choosing any roots.
        _ = try EnginePaths.resolve(environment: environment)
        let sandbox = environment["EBB_SANDBOX"] == "1"
        let home: URL
        if sandbox, let override = environment["EBB_HOME"] { home = URL(fileURLWithPath: override) }
        else { home = FileManager.default.homeDirectoryForCurrentUser }
        let scopes = sandbox ? [.userAgents] : BackgroundItemScope.allCases
        let deadline = ProcessInfo.processInfo.systemUptime + 5
        var items: [BackgroundItem] = []
        var unreadable: [BackgroundItemScope] = []
        var limited = false
        var applicationLookups: [String: BackgroundApplicationReference] = [:]
        for scope in scopes {
            try Task.checkCancellation()
            let entries: (urls: [URL], limited: Bool)
            do { entries = try BackgroundDirectory.entries(at: scope.directory(home: home), limit: 2_000, deadline: deadline) }
            catch is CancellationError { throw CancellationError() }
            catch { unreadable.append(scope); continue }
            limited = limited || entries.limited
            for url in entries.urls {
                try Task.checkCancellation()
                guard ProcessInfo.processInfo.systemUptime < deadline else { limited = true; break }
                do {
                    let plist = try BackgroundPlistReader.read(url)
                    let label = (plist["Label"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? url.deletingPathExtension().lastPathComponent
                    let program = ((plist["Program"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (plist["ProgramArguments"] as? [String])?.first).flatMap { $0.isEmpty ? nil : $0 }
                    let references = BackgroundApplicationResolver.references(plist, program: program) { identifier in
                        if let cached = applicationLookups[identifier] { return cached }
                        guard ProcessInfo.processInfo.systemUptime < deadline else {
                            limited = true
                            return .association(identifier: identifier, resolvedPath: nil)
                        }
                        let association = BackgroundApplicationResolver.lookupAssociation(identifier)
                        applicationLookups[identifier] = association
                        return association
                    }
                    items.append(BackgroundItem(path: url.path, label: label, executable: program, scope: scope, status: Self.status(program), applicationReferences: references))
                } catch is CancellationError { throw CancellationError() }
                catch {
                    items.append(BackgroundItem(path: url.path, label: url.deletingPathExtension().lastPathComponent, executable: nil, scope: scope, status: .unreadable))
                }
            }
        }
        items.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        return BackgroundInventorySnapshot(items: items, unreadableSources: unreadable, limited: limited, checkedAt: Date())
    }

    private static func status(_ program: String?) -> BackgroundItemStatus {
        guard let program, program.hasPrefix("/"), !program.utf8.contains(0) else { return .unverified }
        var info = stat()
        if stat(program, &info) == 0 { return info.st_mode & S_IFMT == S_IFREG ? .targetFound : .unverified }
        // Permission errors and launchd-resolved names are unknown, not broken.
        return errno == ENOENT || errno == ENOTDIR ? .targetUnavailable : .unverified
    }
}
