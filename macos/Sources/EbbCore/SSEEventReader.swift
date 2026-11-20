import Foundation

enum SSEEventReader {
    private final class Delegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        let continuation: AsyncThrowingStream<Data, Error>.Continuation
        init(_ continuation: AsyncThrowingStream<Data, Error>.Continuation) { self.continuation = continuation }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
            guard let http = response as? HTTPURLResponse else {
                continuation.finish(throwing: EbbClientError.invalidResponse)
                completionHandler(.cancel)
                return
            }
            guard (200..<300).contains(http.statusCode) else {
                continuation.finish(throwing: EbbClient.httpError(status: http.statusCode, data: nil))
                completionHandler(.cancel)
                return
            }
            completionHandler(.allow)
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            continuation.yield(data)
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            if let error = error as? URLError, error.code == .cancelled {
                continuation.finish(throwing: CancellationError())
            } else if let error = error as? URLError {
                continuation.finish(throwing: EbbClientError.transport(error))
            } else if let error {
                continuation.finish(throwing: error)
            } else {
                continuation.finish()
            }
        }
    }

    static func read(_ request: URLRequest, session: URLSession, into queue: EbbEventQueue) async throws {
        let task = session.dataTask(with: request)
        var streamContinuation: AsyncThrowingStream<Data, Error>.Continuation!
        let chunks = AsyncThrowingStream<Data, Error> { streamContinuation = $0 }
        streamContinuation.onTermination = { [weak task] _ in task?.cancel() }
        task.delegate = Delegate(streamContinuation)
        defer { task.cancel() }
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            task.resume()
            var parser = SSEParser(), lineBytes: [UInt8] = []
            lineBytes.reserveCapacity(256)
            for try await chunk in chunks {
                try Task.checkCancellation()
                var batch: [EbbEvent] = []
                for byte in chunk {
                    if byte == 0x0A {
                        var line = String(decoding: lineBytes, as: UTF8.self)
                        if line.last == "\r" { line.removeLast() }
                        if let event = try parser.consume(line) { batch.append(event) }
                        lineBytes.removeAll(keepingCapacity: true)
                    } else {
                        lineBytes.append(byte)
                        if lineBytes.count > 1_048_576 { throw EbbClientError.decoding("SSE line exceeds 1 MiB") }
                    }
                }
                if !batch.isEmpty { try await queue.send(batch) }
            }
            var tail: [EbbEvent] = []
            if !lineBytes.isEmpty {
                var line = String(decoding: lineBytes, as: UTF8.self)
                if line.last == "\r" { line.removeLast() }
                if let event = try parser.consume(line) { tail.append(event) }
            }
            if let event = try parser.finish() { tail.append(event) }
            if !tail.isEmpty { try await queue.send(tail) }
        } onCancel: {
            task.cancel()
        }
    }
}
