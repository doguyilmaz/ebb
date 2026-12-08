import Foundation

enum SSEEventReader {
    static func read(_ request: URLRequest, session: URLSession, into queue: EbbEventQueue) async throws {
        do {
            try Task.checkCancellation()
            let (bytes, response) = try await session.bytes(for: request)
            defer { bytes.task.cancel() }
            guard let http = response as? HTTPURLResponse else { throw EbbClientError.invalidResponse }
            guard (200..<300).contains(http.statusCode) else { throw EbbClient.httpError(status: http.statusCode, data: nil) }
            var parser = SSEParser(), lineBytes: [UInt8] = []
            lineBytes.reserveCapacity(256)
            for try await byte in bytes {
                try Task.checkCancellation()
                if byte == 0x0A {
                    var line = String(decoding: lineBytes, as: UTF8.self)
                    if line.last == "\r" { line.removeLast() }
                    if let event = try parser.consume(line) { try await queue.send(event) }
                    lineBytes.removeAll(keepingCapacity: true)
                } else {
                    lineBytes.append(byte)
                    if lineBytes.count > 1_048_576 { throw EbbClientError.decoding("SSE line exceeds 1 MiB") }
                }
            }
            if !lineBytes.isEmpty {
                var line = String(decoding: lineBytes, as: UTF8.self)
                if line.last == "\r" { line.removeLast() }
                if let event = try parser.consume(line) { try await queue.send(event) }
            }
            if let event = try parser.finish() { try await queue.send(event) }
        } catch is CancellationError { throw CancellationError() }
        catch let error as URLError { throw EbbClientError.transport(error) }
    }
}
