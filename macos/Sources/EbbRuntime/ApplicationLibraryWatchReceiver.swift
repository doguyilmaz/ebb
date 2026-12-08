import CoreServices
import Foundation

/// Immutable callback context. AsyncStream's one-slot continuation is thread-safe;
/// FSEvents retains this receiver, never the session or the UI owner.
final class ApplicationLibraryWatchReceiver: Sendable {
    let continuation: AsyncStream<ApplicationLibraryInvalidation>.Continuation
    let roots: [String]
    init(continuation: AsyncStream<ApplicationLibraryInvalidation>.Continuation, roots: [String]) { self.continuation = continuation; self.roots = roots }

    func receive(count: Int, paths: UnsafeMutableRawPointer, flags: UnsafePointer<FSEventStreamEventFlags>) {
        let array = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue()
        guard count >= 0, count <= 4096, CFArrayGetCount(array) == count else { continuation.yield(.changed); return }
        for index in 0..<count {
            let reset = UInt32(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagUserDropped | kFSEventStreamEventFlagKernelDropped | kFSEventStreamEventFlagEventIdsWrapped | kFSEventStreamEventFlagRootChanged | kFSEventStreamEventFlagMount | kFSEventStreamEventFlagUnmount)
            if flags[index] & reset != 0 { continuation.yield(.changed); return }
            guard let raw = CFArrayGetValueAtIndex(array, index) else { continuation.yield(.changed); return }
            let value = unsafeBitCast(raw, to: CFTypeRef.self)
            guard CFGetTypeID(value) == CFStringGetTypeID() else { continuation.yield(.changed); return }
            let string = unsafeBitCast(raw, to: CFString.self)
            guard CFStringGetLength(string) <= 4096 else { continuation.yield(.changed); return }
            if Self.affectsCatalogue(path: string as String, flags: flags[index], roots: roots) { continuation.yield(.changed); return }
        }
    }

    static func affectsCatalogue(path: String, flags: UInt32, roots: [String]) -> Bool {
        // A bundle may change in place during an update. Other downloaded files
        // and cache activity do not trigger a catalogue request.
        if path.split(separator: "/").contains(where: { $0.lowercased().hasSuffix(".app") }) { return true }
        let structural = UInt32(kFSEventStreamEventFlagItemCreated | kFSEventStreamEventFlagItemRemoved | kFSEventStreamEventFlagItemRenamed)
        guard flags & UInt32(kFSEventStreamEventFlagItemIsDir) != 0, flags & structural != 0 else { return false }
        return roots.contains { root in
            if path == root { return true }
            guard path.hasPrefix(root + "/") else { return false }
            return path.dropFirst(root.count + 1).split(separator: "/").count <= 1
        }
    }
}
