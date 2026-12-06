import Darwin
import Foundation

enum BackgroundDirectory {
    static func entries(at root: URL, limit: Int, deadline: TimeInterval, expected: BackgroundFileIdentity? = nil,
                        inspect: ((Int32, String) throws -> Void)? = nil) throws -> (urls: [URL], limited: Bool) {
        let directory: UnsafeMutablePointer<DIR>?
        if let expected {
            let descriptor = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            var info = stat()
            guard fstat(descriptor, &info) == 0, BackgroundFileIdentity(info) == expected else {
                close(descriptor)
                throw BackgroundControlError.configurationChanged
            }
            directory = fdopendir(descriptor)
            if directory == nil {
                let failure = errno
                close(descriptor)
                throw POSIXError(POSIXErrorCode(rawValue: failure) ?? .EIO)
            }
        } else {
            directory = opendir(root.path)
        }
        guard let directory else {
            if errno == ENOENT { return ([], false) }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        defer { closedir(directory) }
        var urls: [URL] = []
        var entryCount = 0
        while true {
            try Task.checkCancellation()
            if ProcessInfo.processInfo.systemUptime >= deadline { return (urls, true) }
            errno = 0
            guard let entry = readdir(directory) else {
                if errno != 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
                return (urls, false)
            }
            entryCount += 1
            if inspect != nil && entryCount > 2_048 { return (urls, true) }
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) {
                    expected == nil ? String(cString: $0) : String(validatingCString: $0)
                }
            }
            guard let name else {
                if inspect != nil { return (urls, true) }
                continue
            }
            guard (inspect != nil || !name.hasPrefix(".")), (name as NSString).pathExtension.lowercased() == "plist" else { continue }
            guard urls.count < limit else { return (urls, true) }
            try inspect?(dirfd(directory), name)
            urls.append(root.appendingPathComponent(name))
        }
    }
}
