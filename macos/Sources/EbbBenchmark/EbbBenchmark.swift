import Darwin
import Foundation

@main
struct EbbBenchmark {
    static func main() async {
        do { try await run() }
        catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(EXIT_FAILURE)
        }
    }

    private static func run() async throws {
        let args = CommandLine.arguments
        if args.count == 4, args[1] == "--connection-benchmark", let baseURL = URL(string: args[2]) {
            try await ConnectionBenchmark.run(baseURL: baseURL, tokenFile: URL(fileURLWithPath: args[3]))
            return
        }
        if args.count == 5, args[1] == "--http", let baseURL = URL(string: args[2]) {
            try await APIBenchmark.run(baseURL: baseURL, token: args[3], payload: URL(fileURLWithPath: args[4]))
            return
        }
        guard args.count >= 2 else { throw NSError(domain: "EbbBenchmark", code: 1, userInfo: [NSLocalizedDescriptionKey: "usage: EbbBenchmark ROOT [REPETITIONS]"]) }
        let count = max(1, Int(args.count > 2 ? args[2] : "7") ?? 7)
        guard let resolved = realpath(args[1], nil) else { throw POSIXError(.ENOENT) }
        let root = String(cString: resolved)
        free(resolved)
        let reader = BulkEnumeration()
        let expected = try reader.scan(root: root) // untimed warm-up
        var samples: [Double] = []
        for _ in 0..<count {
            let start = ProcessInfo.processInfo.systemUptime
            let result = try reader.scan(root: root)
            samples.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
            guard result == expected else { throw NSError(domain: "EbbBenchmark", code: 2, userInfo: [NSLocalizedDescriptionKey: "fixture changed during measurement"]) }
        }
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let result = BenchmarkResult(kind: "swift-c-bulk-enumeration", milliseconds: samples, totals: expected, peakRSSBytes: Int64(usage.ru_maxrss))
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        print(String(decoding: try encoder.encode(result), as: UTF8.self))
    }
}
