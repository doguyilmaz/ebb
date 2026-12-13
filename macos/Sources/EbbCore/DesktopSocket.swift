import Darwin
import Foundation

struct EngineResponse: Sendable {
    let statusCode: Int
    var kind: UInt16 = 0
}

struct DesktopEndpoint: Sendable {
    let path: String
    let pid: pid_t

    init(instance: String, pid: Int) throws {
        guard instance.utf8.count == 48, instance.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              let process = pid_t(exactly: pid), process > 0 else { throw EbbClientError.invalidEndpoint }
        self.path = "/tmp/ebb-" + instance + "/engine"
        self.pid = process
    }

    func request(token: String, method: String, url: URL, body: Data?) throws -> Data {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              (body?.count ?? 0) <= 1 << 20 else { throw EbbClientError.invalidEndpoint }
        let target = parts.percentEncodedPath + (parts.percentEncodedQuery.map { "?" + $0 } ?? "")
        let line = token + "\n" + method + " " + target + "\n"
        let length = line.utf8.count + (body?.count ?? 0)
        guard length <= 2 << 20 else { throw EbbClientError.invalidEndpoint }
        var bytes = Data("EBB1".utf8)
        withUnsafeBytes(of: UInt32(length).littleEndian) { bytes.append(contentsOf: $0) }
        bytes.append(contentsOf: line.utf8)
        if let body { bytes.append(body) }
        return bytes
    }
}

// One writer/reader per operation. Cancellation only shuts down the socket.
// The final reference closes it, so a late cancellation cannot hit a reused fd.
final class DesktopSocket: @unchecked Sendable {
    private let fd: Int32
    private let endpoint: DesktopEndpoint
    private let timeout: TimeInterval
    private let cancelled = NSLock()
    private var stopped = false

    init(endpoint: DesktopEndpoint, timeout: TimeInterval) throws {
        self.endpoint = endpoint
        self.timeout = timeout
        fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw Self.failure() }
    }

    deinit { Darwin.close(fd) }

    private static func failure() -> EbbClientError {
        .transport(URLError(errno == EAGAIN || errno == ETIMEDOUT ? .timedOut : .networkConnectionLost))
    }

    private func open() throws {
        var yes: Int32 = 1
        let seconds = timeout.isFinite ? max(0.001, min(timeout, 86400)) : 30
        var duration = timeval(tv_sec: Int(seconds), tv_usec: Int32(seconds.truncatingRemainder(dividingBy: 1) * 1_000_000))
        let size = socklen_t(MemoryLayout<timeval>.size)
        guard fcntl(fd, F_SETFD, FD_CLOEXEC) == 0,
              setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size)) == 0,
              setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &duration, size) == 0,
              setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &duration, size) == 0 else { throw Self.failure() }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let path = endpoint.path.utf8CString
        guard path.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw EbbClientError.invalidEndpoint }
        withUnsafeMutableBytes(of: &address.sun_path) { dest in
            path.withUnsafeBytes { dest.copyMemory(from: $0) }
        }
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard result == 0 else { throw Self.failure() }
        var peer: pid_t = 0
        var length = socklen_t(MemoryLayout<pid_t>.size)
        var user: uid_t = 0
        var group: gid_t = 0
        guard getpeereid(fd, &user, &group) == 0, user == geteuid(),
              getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &peer, &length) == 0, peer == endpoint.pid
        else { throw EbbClientError.invalidEndpoint }
        if cancelled.withLock({ stopped }) { throw CancellationError() }
    }

    private func write(_ bytes: Data) throws {
        try open()
        try bytes.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                let n = Darwin.send(fd, buffer.baseAddress! + offset, buffer.count - offset, 0)
                if n < 0 && errno == EINTR { continue }
                guard n > 0 else { throw Self.failure() }
                offset += n
            }
        }
    }

    private func read(_ length: Int) throws -> Data {
        var bytes = Data(count: length)
        try bytes.withUnsafeMutableBytes { buffer in
            var offset = 0
            while offset < length {
                let n = Darwin.recv(fd, buffer.baseAddress! + offset, length - offset, 0)
                if n < 0 && errno == EINTR { continue }
                guard n > 0 else { throw Self.failure() }
                offset += n
            }
        }
        return bytes
    }

    private func receive() throws -> (Data, EngineResponse) {
        let header = try read(8)
        let (length, status, kind) = header.withUnsafeBytes {
            (UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)),
             UInt16(littleEndian: $0.loadUnaligned(fromByteOffset: 4, as: UInt16.self)),
             UInt16(littleEndian: $0.loadUnaligned(fromByteOffset: 6, as: UInt16.self)))
        }
        guard length <= 256 << 20, (100...599).contains(status), kind <= 4 else { throw EbbClientError.invalidResponse }
        return (try read(Int(length)), EngineResponse(statusCode: Int(status), kind: kind))
    }

    func frame(_ request: Data?) async throws -> (Data, EngineResponse) {
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            do {
                return try await withCheckedThrowingContinuation { continuation in
                    DispatchQueue.global(qos: .userInitiated).async { [self] in
                        continuation.resume(with: Result {
                            if let request { try write(request) }
                            return try receive()
                        })
                    }
                }
            } catch {
                try Task.checkCancellation()
                throw error
            }
        } onCancel: { [self] in
            cancelled.withLock { stopped = true }
            shutdown(fd, SHUT_RDWR)
        }
    }
}
