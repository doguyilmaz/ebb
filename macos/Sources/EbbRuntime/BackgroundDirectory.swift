import Darwin
import Foundation

enum BackgroundDirectory {
    static func entries(at root: URL, limit: Int, deadline: TimeInterval) throws -> (urls: [URL], limited: Bool) {
        guard let directory = opendir(root.path) else {
            if errno == ENOENT { return ([], false) }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        defer { closedir(directory) }
        var urls: [URL] = []
        while true {
            try Task.checkCancellation()
            if ProcessInfo.processInfo.systemUptime >= deadline { return (urls, true) }
            errno = 0
            guard let entry = readdir(directory) else {
                if errno != 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
                return (urls, false)
            }
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) { String(cString: $0) }
            }
            guard !name.hasPrefix("."), (name as NSString).pathExtension.lowercased() == "plist" else { continue }
            guard urls.count < limit else { return (urls, true) }
            urls.append(root.appendingPathComponent(name))
        }
    }
}
