import AppKit
import Testing
@testable import EbbDesktop

struct AppIconLoaderTests {
    @Test @MainActor func thumbnailPreservesAspectRatioAndTransparency() throws {
        let canvas = try #require(CGContext(data: nil, width: 256, height: 128, bitsPerComponent: 8, bytesPerRow: 0,
                                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        canvas.setFillColor(red: 0.8, green: 0.2, blue: 0.1, alpha: 1)
        canvas.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
        let original = try #require(canvas.makeImage())
        let expected = try #require(sRGBPixels(original).colorAt(x: 32, y: 32))
        let source = NSImage(cgImage: original, size: .zero)
        let precedingContext = NSGraphicsContext.current
        let thumbnail = try #require(AppIconLoader.thumbnail(of: source))
        #expect(NSGraphicsContext.current === precedingContext)
        #expect(thumbnail.width == AppIconLoader.maximumPixelSize)
        #expect(thumbnail.height == thumbnail.width / 2)
        let pixels = try sRGBPixels(thumbnail)
        let fill = try #require(pixels.colorAt(x: 16, y: 16))
        let transparent = try #require(pixels.colorAt(x: 112, y: 16))
        #expect(abs(fill.redComponent - expected.redComponent) < 0.02)
        #expect(abs(fill.greenComponent - expected.greenComponent) < 0.02)
        #expect(abs(fill.blueComponent - expected.blueComponent) < 0.02)
        #expect(fill.alphaComponent == 1)
        #expect(transparent.alphaComponent == 0)
    }

    @Test func aNewMetadataObservationReloadsTheSamePathWithoutReusingOldPixels() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-icon-revision-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let pixels = directory.appendingPathComponent("pixels")
        let first = try bitmap(), second = try bitmap()
        try Data([1]).write(to: pixels)
        let loader = AppIconLoader(read: { _ in (try? Data(contentsOf: pixels).first) == 1 ? first : second })
        let old = AppIconRequest(path: "/owned/Studio.app", revision: "metadata-one"), updated = AppIconRequest(path: old.path, revision: "metadata-two")
        #expect(await loader.image(for: old) === first)
        try Data([2]).write(to: pixels)
        #expect(await loader.image(for: old) === first)
        #expect(await loader.image(for: updated) === second)
        #expect(await loader.image(for: updated) === second)
    }
    @Test func capacityEvictsTheLeastRecentlyUsedIconWithoutDroppingRecentOnes() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-icon-eviction-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let image = try bitmap()
        let data = Data([1])
        let loader = AppIconLoader(read: { path in try? data.write(to: directory.appendingPathComponent(URL(fileURLWithPath: path).lastPathComponent)); return image })
        for index in 0..<256 { _ = await loader.image(for: AppIconRequest(path: "/\(index).app")) }
        _ = await loader.image(for: AppIconRequest(path: "/0.app"))
        for index in [0, 1] { try FileManager.default.removeItem(at: directory.appendingPathComponent("\(index).app")) }
        _ = await loader.image(for: AppIconRequest(path: "/256.app"))
        _ = await loader.image(for: AppIconRequest(path: "/0.app"))
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("0.app").path))
        _ = await loader.image(for: AppIconRequest(path: "/1.app"))
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("1.app").path))
    }
    @Test func cancelledRequestsDoNotReadNewThumbnailsOrReturnCachedOnes() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-icon-loader-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let image = try bitmap(), marker = directory.appendingPathComponent("read")
        let loader = AppIconLoader(read: { _ in try? Data([1]).write(to: marker); return image })
        #expect(await loader.image(for: AppIconRequest(path: "/cached.app")) === image)
        try FileManager.default.removeItem(at: marker)
        for path in ["/cached.app", "/new.app"] {
            let gate = ReviewResponseGate(endpoint: "icon")
            let task = Task { await gate.pause("icon"); return await loader.image(for: AppIconRequest(path: path)) }
            await gate.waitUntilHeld(); task.cancel(); await gate.release()
            #expect(await task.value == nil)
            #expect(!FileManager.default.fileExists(atPath: marker.path))
        }
        #expect(await loader.image(for: AppIconRequest(path: "/new.app")) === image)
        #expect(FileManager.default.fileExists(atPath: marker.path))
    }

    @Test func cancellationDuringAnUninterruptibleReadDoesNotPopulateTheCache() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-icon-cache-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let image = try bitmap(), marker = directory.appendingPathComponent("reads")
        let loader = AppIconLoader(read: { _ in
            let count = (try? String(contentsOf: marker, encoding: .utf8)).flatMap(Int.init) ?? 0
            try? String(count + 1).write(to: marker, atomically: true, encoding: .utf8)
            if count == 0 { withUnsafeCurrentTask { $0?.cancel() } }
            return image
        })
        let cancelled = Task { await loader.image(for: AppIconRequest(path: "/application.app")) }
        #expect(await cancelled.value == nil)
        #expect(await loader.image(for: AppIconRequest(path: "/application.app")) === image)
        #expect(await loader.image(for: AppIconRequest(path: "/application.app")) === image)
        #expect(try String(contentsOf: marker, encoding: .utf8) == "2")
    }

    private func bitmap() throws -> CGImage {
        let context = try #require(CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        return try #require(context.makeImage())
    }

    private func sRGBPixels(_ image: CGImage) throws -> NSBitmapImageRep {
        // Compare what Core Graphics actually draws in a common colour space.
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return NSBitmapImageRep(cgImage: try #require(context.makeImage()))
    }
}
