import CEbbProcess
import Darwin
import Foundation

enum OwnedProcessRunner {
    static func run(executable: String, arguments: [String], environment: [String: String], timeout: Double, outputLimit: Int = 8 * 1024 * 1024) async throws -> OwnedProcessOutput {
        guard timeout.isFinite, !executable.contains("\0"), arguments.allSatisfy({ !$0.contains("\0") }), environment.allSatisfy({ !$0.key.contains("\0") && !$0.value.contains("\0") }) else { throw BrewError.processUnavailable }
        let cancellation = try OwnedProcessCancellation()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { completion in
                DispatchQueue.global(qos: .utility).async {
                    let argv = ([executable] + arguments).map { strdup($0) } + [nil]
                    let env = environment.sorted { $0.key < $1.key }.map { strdup($0.key + "=" + $0.value) } + [nil]
                    defer { argv.forEach { free($0) }; env.forEach { free($0) } }
                    guard argv.dropLast().allSatisfy({ $0 != nil }), env.dropLast().allSatisfy({ $0 != nil }) else {
                        completion.resume(throwing: BrewError.processUnavailable); return
                    }
                    var result = argv.withUnsafeBufferPointer { args in
                        env.withUnsafeBufferPointer { values in
                            ebb_process_run(executable, args.baseAddress, values.baseAddress, min(1800, max(0.01, timeout)), outputLimit, cancellation.pointer)
                        }
                    }
                    defer { ebb_process_result_destroy(&result) }
                    let data = result.output.map { Data(bytes: $0, count: result.output_count) } ?? Data()
                    let diagnostic = result.diagnostic.map { String(decoding: UnsafeBufferPointer(start: UnsafeRawPointer($0).assumingMemoryBound(to: UInt8.self), count: result.diagnostic_count), as: UTF8.self) } ?? ""
                    switch result.reason {
                    case 0: completion.resume(returning: OwnedProcessOutput(status: result.status, output: data, diagnostic: diagnostic))
                    case 1: completion.resume(throwing: CancellationError())
                    case 2: completion.resume(throwing: BrewError.timedOut)
                    case 3: completion.resume(throwing: BrewError.outputLimit)
                    default: completion.resume(throwing: BrewError.processFailed(result.system_error))
                    }
                }
            }
        } onCancel: { cancellation.request() }
    }
}
