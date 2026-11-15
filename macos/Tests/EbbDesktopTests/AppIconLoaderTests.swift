import Foundation
import Testing
@testable import EbbDesktop

struct AppIconLoaderTests {
    @Test func cancelledRequestsDoNotReadNewThumbnailsOrReturnCachedOnes() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-icon-loader-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let data = Data([1, 2, 3]), marker = directory.appendingPathComponent("read")
        let loader = AppIconLoader(read: { _ in try? data.write(to: marker); return data })
        #expect(await loader.data(for: "/cached.app") == data)
        try FileManager.default.removeItem(at: marker)
        for path in ["/cached.app", "/new.app"] {
            let gate = ReviewResponseGate(endpoint: "icon")
            let task = Task { await gate.pause("icon"); return await loader.data(for: path) }
            await gate.waitUntilHeld(); task.cancel(); await gate.release()
            #expect(await task.value == nil)
            #expect(!FileManager.default.fileExists(atPath: marker.path))
        }
        #expect(await loader.data(for: "/new.app") == data)
        #expect(FileManager.default.fileExists(atPath: marker.path))
    }

    @Test func cancellationDuringAnUninterruptibleReadDoesNotPopulateTheCache() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-icon-cache-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let data = Data([1, 2, 3]), marker = directory.appendingPathComponent("reads")
        let loader = AppIconLoader(read: { _ in
            let count = (try? String(contentsOf: marker, encoding: .utf8)).flatMap(Int.init) ?? 0
            try? String(count + 1).write(to: marker, atomically: true, encoding: .utf8)
            if count == 0 { withUnsafeCurrentTask { $0?.cancel() } }
            return data
        })
        let cancelled = Task { await loader.data(for: "/application.app") }
        #expect(await cancelled.value == nil)
        #expect(await loader.data(for: "/application.app") == data)
        #expect(await loader.data(for: "/application.app") == data)
        #expect(try String(contentsOf: marker, encoding: .utf8) == "2")
    }
}
