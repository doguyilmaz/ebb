import Foundation
import Testing
@testable import EbbDesktop

struct AppIconLoaderTests {
    @Test func aNewMetadataObservationReloadsTheSamePathWithoutReusingOldPixels() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-icon-revision-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let pixels = directory.appendingPathComponent("pixels"), first = Data([1]), second = Data([2])
        try first.write(to: pixels)
        let loader = AppIconLoader(read: { _ in try? Data(contentsOf: pixels) })
        let old = AppIconRequest(path: "/owned/Studio.app", revision: "metadata-one"), updated = AppIconRequest(path: old.path, revision: "metadata-two")
        #expect(await loader.data(for: old) == first)
        try second.write(to: pixels)
        #expect(await loader.data(for: old) == first)
        #expect(await loader.data(for: updated) == second)
        #expect(await loader.data(for: updated) == second)
    }
    @Test func capacityEvictsTheLeastRecentlyUsedIconWithoutDroppingRecentOnes() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-icon-eviction-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let data = Data([1])
        let loader = AppIconLoader(read: { path in try? data.write(to: directory.appendingPathComponent(URL(fileURLWithPath: path).lastPathComponent)); return data })
        for index in 0..<256 { _ = await loader.data(for: "/\(index).app") }
        _ = await loader.data(for: "/0.app")
        for index in [0, 1] { try FileManager.default.removeItem(at: directory.appendingPathComponent("\(index).app")) }
        _ = await loader.data(for: "/256.app")
        _ = await loader.data(for: "/0.app")
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("0.app").path))
        _ = await loader.data(for: "/1.app")
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("1.app").path))
    }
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
