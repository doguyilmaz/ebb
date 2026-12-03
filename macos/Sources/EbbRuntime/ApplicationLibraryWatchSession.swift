import CoreServices
import Darwin
import Foundation

/// All mutable native state belongs to `queue`. Public calls enqueue work;
/// callbacks use only an immutable receiver and the thread-safe continuation.
final class ApplicationLibraryWatchSession: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.ebb.library-observation", qos: .utility)
    private let continuation: AsyncStream<ApplicationLibraryInvalidation>.Continuation
    private struct WatchedDirectory {
        let path: String
        let resolved: String
        let device: dev_t
        let inode: ino_t

        init?(_ path: String, resolved: String) {
            var info = stat()
            guard resolved != "/", stat(resolved, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
                  info.st_flags & 0x40000000 == 0 else { return nil }
            self.path = path
            self.resolved = resolved
            device = info.st_dev
            inode = info.st_ino
        }

        var stillMatches: Bool {
            guard let current = WatchedDirectory(path, resolved: URL(fileURLWithPath: path).resolvingSymlinksInPath().path) else { return false }
            return current.device == device && current.inode == inode && current.resolved.utf8.elementsEqual(resolved.utf8)
        }
    }

    private var directories: [WatchedDirectory] = []
    private var covered: [(path: String, root: String)] = []

    private static func covers(_ root: String, _ path: String) -> Bool {
        path.utf8.elementsEqual(root.utf8) || path.utf8.starts(with: (root + "/").utf8)
    }
    private var stream: FSEventStreamRef?
    private var stopped = false
    init(continuation: AsyncStream<ApplicationLibraryInvalidation>.Continuation) { self.continuation = continuation }

    func start(paths: [String]) async throws -> [String] {
        try await withCheckedThrowingContinuation { completion in
            queue.async {
                guard !self.stopped else { completion.resume(throwing: CancellationError()); return }
                var roots: [String] = [], omitted: [String] = []
                for path in paths.sorted(by: { $0.count < $1.count }) {
                    let real = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
                    if let covering = roots.first(where: { Self.covers($0, real) }) {
                        self.covered.append((path, covering))
                        continue
                    }
                    guard let directory = WatchedDirectory(path, resolved: real) else { omitted.append(path); continue }
                    self.directories.append(directory)
                    roots.append(real)
                }
                guard !roots.isEmpty else { completion.resume(throwing: ApplicationLibraryWatchError.unavailable); return }
                let receiver = ApplicationLibraryWatchReceiver(continuation: self.continuation, roots: roots)
                var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(receiver).toOpaque(), retain: { raw in
                    guard let raw else { return nil }; return UnsafeRawPointer(Unmanaged<ApplicationLibraryWatchReceiver>.fromOpaque(raw).retain().toOpaque())
                }, release: { raw in if let raw { Unmanaged<ApplicationLibraryWatchReceiver>.fromOpaque(raw).release() } }, copyDescription: nil)
                let options = UInt32(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagWatchRoot)
                guard let stream = FSEventStreamCreate(kCFAllocatorDefault, { _, raw, count, paths, flags, _ in
                    guard let raw else { return }; Unmanaged<ApplicationLibraryWatchReceiver>.fromOpaque(raw).takeUnretainedValue().receive(count: count, paths: paths, flags: flags)
                }, &context, roots as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5, options) else {
                    completion.resume(throwing: ApplicationLibraryWatchError.unavailable); return
                }
                FSEventStreamSetDispatchQueue(stream, self.queue)
                guard FSEventStreamStart(stream) else {
                    FSEventStreamInvalidate(stream); FSEventStreamRelease(stream)
                    completion.resume(throwing: ApplicationLibraryWatchError.unavailable); return
                }
                self.stream = stream
                // Close the gap between the previous catalogue read and starting
                // the native stream. Further invalidations retain one pending read.
                self.continuation.yield(.initial)
                completion.resume(returning: omitted)
            }
        }
    }
    func coversCurrentDirectories() async -> Bool {
        await withCheckedContinuation { reply in
            queue.async {
                guard !self.stopped, self.stream != nil, self.directories.allSatisfy(\.stillMatches) else {
                    reply.resume(returning: false)
                    return
                }
                reply.resume(returning: self.covered.allSatisfy { location in
                    Self.covers(location.root, URL(fileURLWithPath: location.path).resolvingSymlinksInPath().path)
                })
            }
        }
    }

    func stopSoon() { queue.async { self.close() } }
    func stop() async { await withCheckedContinuation { completion in queue.async { self.close(); completion.resume() } } }
    private func close() {
        guard !stopped else { return }; stopped = true
        if let stream { FSEventStreamStop(stream); FSEventStreamInvalidate(stream); FSEventStreamRelease(stream); self.stream = nil }
        continuation.finish()
    }
}
