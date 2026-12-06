import EbbCore
import Foundation

struct APIBenchmark {
    static func run(baseURL: URL, token: String, payload: URL) async throws {
        let data = try Data(contentsOf: payload)
        let expected = try JSONDecoder().decode(DiskSlice.self, from: data)
        var decode: [Double] = []
        for _ in 0..<101 {
            let start = ProcessInfo.processInfo.systemUptime
            let value = try JSONDecoder().decode(DiskSlice.self, from: data)
            guard value == expected else { throw URLError(.cannotDecodeContentData) }
            decode.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
        }
        try emit(kind: "swift-json-decode-and-verify", samples: decode, bytes: data.count)
        let client = try EbbClient(baseURL: baseURL, token: token)
        let warm: DiskSlice = try await client.get("/tree?depth=4&maxNodes=250&minShare=0")
        guard warm == expected else { throw URLError(.cannotDecodeContentData) }
        var http: [Double] = []
        for _ in 0..<101 {
            let start = ProcessInfo.processInfo.systemUptime
            let value: DiskSlice = try await client.get("/tree?depth=4&maxNodes=250&minShare=0")
            guard value == expected else { throw URLError(.cannotDecodeContentData) }
            http.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
        }
        try emit(kind: "swift-urlsession-http-query-decode-and-verify", samples: http, bytes: data.count)
    }

    private static func emit(kind: String, samples: [Double], bytes: Int) throws {
        let data = try JSONSerialization.data(withJSONObject: ["kind": kind, "milliseconds": samples, "payloadBytes": bytes], options: [.sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    }
}
