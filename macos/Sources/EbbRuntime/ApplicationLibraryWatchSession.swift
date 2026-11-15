import CoreServices
import Darwin
import Foundation

/// All mutable native state belongs to `queue`. Public calls enqueue work;
/// callbacks use only an immutable receiver and the thread-safe continuation.
final class ApplicationLibraryWatchSession: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.ebb.library-observation", qos: .utility)
    private let continuation: AsyncStream<ApplicationLibraryInvalidation>.Continuation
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
                    if roots.contains(where: { real == $0 || real.hasPrefix($0 + "/") }) { continue }
                    var info = stat()
                    guard real != "/", stat(real, &info) == 0, info.st_mode & S_IFMT == S_IFDIR, info.st_flags & 0x40000000 == 0 else { omitted.append(path); continue }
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
    func stopSoon() { queue.async { self.close() } }
    func stop() async { await withCheckedContinuation { completion in queue.async { self.close(); completion.resume() } } }
    private func close() {
        guard !stopped else { return }; stopped = true
        if let stream { FSEventStreamStop(stream); FSEventStreamInvalidate(stream); FSEventStreamRelease(stream); self.stream = nil }
        continuation.finish()
    }
}
