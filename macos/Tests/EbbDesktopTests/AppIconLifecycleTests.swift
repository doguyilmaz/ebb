import AppKit
import Testing
@testable import EbbDesktop

@MainActor
struct AppIconLifecycleTests {
    @Test func recreatedWarmCellDisplaysTheSameImageSynchronouslyWithoutAnotherRead() async throws {
        let gate = AppIconReadGate(), cache = AppIconImageCache()
        let first = AppIconNSView(read: { await gate.read($0.path) }, cache: cache)
        first.configure(path: "/Warm.app", name: "Warm", revision: "one", bundleID: "com.example.warm")
        let task = try #require(first.task)
        await gate.waitUntilRequested("/Warm.app"); await gate.release("/Warm.app", image: try bitmap(.red)); await task.value
        let image = try #require(first.image.image)
        first.detach()
        let replacement = AppIconNSView(read: { _ in Issue.record("Warm cell should not start a read"); return nil }, cache: cache)
        replacement.configure(path: "/Warm.app", name: "Warm", revision: "one", bundleID: "com.example.warm")
        #expect(replacement.image.image === image)
        #expect(replacement.task == nil)
        replacement.detach()
    }

    @Test func historicalIconUsesOnlyTheEarlierRevisionAndDiscardsAnInFlightLookup() async throws {
        let path = "/Old.app", cache = AppIconImageCache(), gate = AppIconReadGate()
        let icon = AppIconNSView(read: { await gate.read($0.revision ?? $0.path) }, cache: cache)
        icon.configure(path: path, name: "Old", revision: "old")
        let pending = try #require(icon.task)
        await gate.waitUntilRequested("old")
        icon.configure(path: path, name: "Old", revision: "old", cachedOnly: true)
        await gate.release("old", image: try bitmap(.blue))
        await pending.value
        #expect(icon.image.image == nil)
        #expect(icon.task == nil)
        let archived = NSImage(cgImage: try bitmap(.red), size: .zero)
        cache.insert(archived, for: .init(path: path, revision: "archived"))
        icon.configure(path: path, name: "Old", revision: "archived", cachedOnly: true)
        #expect(icon.image.image === archived)
        icon.configure(path: path, name: "Old", revision: "uncached", cachedOnly: true)
        #expect(icon.image.image == nil)
        #expect(icon.task == nil)
        #expect(icon.subviews.compactMap { $0 as? NSTextField }.contains { $0.stringValue == "O" && !$0.isHidden })
        icon.configure(path: path, name: "Old", revision: "uncached")
        let fresh = try #require(icon.task)
        await gate.waitUntilRequested("uncached")
        await gate.release("uncached", image: try bitmap(.blue))
        await fresh.value
        #expect(icon.image.image != nil)
    }

    @Test func presentationCacheBoundsImagesAndNeverAliasesAnotherRevision() throws {
        let cache = AppIconImageCache(capacity: 2), image = NSImage(cgImage: try bitmap(.red), size: .zero)
        let a = AppIconRequest(path: "/A.app", revision: "one"), b = AppIconRequest(path: "/B.app"), c = AppIconRequest(path: "/C.app")
        cache.insert(image, for: a); cache.insert(image, for: b)
        #expect(cache.image(for: a) === image)
        cache.insert(image, for: c)
        #expect(cache.image(for: b) == nil)
        #expect(cache.image(for: a) === image)
        #expect(cache.image(for: AppIconRequest(path: "/A.app", revision: "two")) == nil)
        #expect(cache.image(for: AppIconRequest(path: "/A.app", revision: "one", bundleID: "com.example.replacement")) == nil)
    }

    @Test func overlappingCellsShareOnePresentationOfTheSameBitmap() async throws {
        let cache = AppIconImageCache()
        let list = AppIconReadGate(), detail = AppIconReadGate()
        let listIcon = AppIconNSView(read: { await list.read($0.path) }, cache: cache)
        let detailIcon = AppIconNSView(read: { await detail.read($0.path) }, cache: cache)
        let path = "/A.app"
        for icon in [listIcon, detailIcon] { icon.configure(path: path, name: "Archive", revision: "same") }
        let listTask = try #require(listIcon.task), detailTask = try #require(detailIcon.task)
        let pixels = try bitmap(.red)
        await list.waitUntilRequested(path); await detail.waitUntilRequested(path)
        await detail.release(path, image: pixels); await detailTask.value
        await list.release(path, image: pixels); await listTask.value
        let shown = try #require(detailIcon.image.image)
        #expect(listIcon.image.image === shown)
    }
    @Test func samePathRevisionChangesClearTheirEarlierIconAndRejectLatePixels() async throws {
        let gate = AppIconReadGate()
        let view = AppIconNSView(read: { await gate.read($0.path + "|" + ($0.revision ?? "")) })
        view.configure(path: "/A.app", name: "Archive", revision: "one"); let first = try #require(view.task)
        await gate.waitUntilRequested("/A.app|one"); await gate.release("/A.app|one", image: try bitmap(.red)); await first.value
        view.configure(path: "/A.app", name: "Archive", revision: "two"); let old = try #require(view.task)
        #expect(view.image.image == nil)
        await gate.waitUntilRequested("/A.app|two")
        view.configure(path: "/A.app", name: "Archive", revision: "three"); let current = try #require(view.task)
        await gate.waitUntilRequested("/A.app|three"); await gate.release("/A.app|three", image: try bitmap(.blue)); await current.value
        await gate.release("/A.app|two", image: try bitmap(.red)); await old.value
        #expect(try pixel(view).blueComponent > 0.9)
        #expect(view.representedSource?.revision == "three")
        view.configure(path: "/A.app", name: "Archive", revision: "three"); #expect(view.task == nil)
    }
    @Test func reusingAnIconImmediatelyClearsThePreviousImageUntilTheNewOneIsReady() async throws {
        let gate = AppIconReadGate()
        let view = AppIconNSView(read: { await gate.read($0.path) })
        view.configure(path: "/A.app", name: "Archive")
        let first = try #require(view.task)
        await gate.waitUntilRequested("/A.app"); await gate.release("/A.app", image: try bitmap(.red)); await first.value
        #expect(view.image.image != nil)
        view.configure(path: "/B.app", name: "Browser")
        #expect(view.image.image == nil)
        #expect(view.representedPath == "/B.app")
        let second = try #require(view.task)
        await gate.waitUntilRequested("/B.app"); await gate.release("/B.app", image: try bitmap(.blue)); await second.value
        let color = try pixel(view)
        #expect(color.blueComponent > color.redComponent + 0.5)
    }

    @Test func aLateUncancelledImageReadCannotReplaceTheNewApplicationIcon() async throws {
        let gate = AppIconReadGate()
        let view = AppIconNSView(read: { await gate.read($0.path) })
        view.configure(path: "/A.app", name: "Archive"); let old = try #require(view.task)
        await gate.waitUntilRequested("/A.app")
        view.configure(path: "/B.app", name: "Browser"); let current = try #require(view.task)
        await gate.waitUntilRequested("/B.app"); await gate.release("/B.app", image: try bitmap(.blue)); await current.value
        await gate.release("/A.app", image: try bitmap(.red)); await old.value
        let color = try pixel(view)
        #expect(color.blueComponent > color.redComponent + 0.5)
        #expect(view.representedPath == "/B.app")
    }

    @Test func dismantlingAViewRejectsItsPendingImageAndCannotRestartIt() async throws {
        let gate = AppIconReadGate()
        let view = AppIconNSView(read: { await gate.read($0.path) })
        view.configure(path: "/A.app", name: "Archive"); let task = try #require(view.task)
        await gate.waitUntilRequested("/A.app")
        NativeInstalledAppIcon.dismantleNSView(view, coordinator: ())
        await gate.release("/A.app", image: try bitmap(.red)); await task.value
        view.configure(path: "/B.app", name: "Browser")
        #expect(view.isDetached)
        #expect(view.image.image == nil && view.representedPath == nil && view.task == nil)
    }

    @Test func anImageReadDoesNotKeepItsViewAliveWhileTheReaderIgnoresCancellation() async throws {
        let gate = AppIconReadGate()
        weak var released: AppIconNSView?
        var task: Task<Void, Never>?
        autoreleasepool {
            let view = AppIconNSView(read: { await gate.read($0.path) })
            released = view; view.configure(path: "/A.app", name: "Archive"); task = view.task
        }
        #expect(released == nil)
        await gate.waitUntilRequested("/A.app"); await gate.release("/A.app", image: nil); await task?.value
    }

    @Test func evictionReplacementAndClosingReleaseIconImages() {
        var cache: AppIconCache<NSObject>? = AppIconCache(capacity: 2)
        let first = AppIconRequest(path: "/First.app")
        let second = AppIconRequest(path: "/Second.app")
        weak var retired: NSObject?
        weak var replaced: NSObject?
        weak var remaining: NSObject?
        do {
            let a = NSObject(), b = NSObject()
            cache?.insert(a, for: first)
            cache?.insert(b, for: second)
            retired = b
            replaced = a
        }
        #expect(cache?.image(for: first) === replaced)
        do {
            let c = NSObject()
            cache?.insert(c, for: AppIconRequest(path: "/Third.app"))
            remaining = c
        }
        #expect(retired == nil)
        cache?.insert(NSObject(), for: first)
        #expect(replaced == nil)
        #expect(remaining != nil)
        cache = nil
        #expect(remaining == nil)
    }

    @Test func scrollingBackThroughAWarmIconLibrary() throws {
        let cache = AppIconImageCache(capacity: 256)
        let icons = (0..<256).map { AppIconRequest(path: "/Applications/Studio-\($0).app", revision: "v1") }
        let image = NSImage(cgImage: try bitmap(.red), size: NSSize(width: 2, height: 2))
        for icon in icons { cache.insert(image, for: icon) }
        var hits = 0
        var milliseconds: [Double] = []
        for _ in 0..<5 {
            let start = ProcessInfo.processInfo.systemUptime
            for _ in 0..<4 {
                for icon in icons where cache.image(for: icon) === image { hits += 1 }
            }
            milliseconds.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
        }
        #expect(hits == 5120)
        print("APP_ICON_PRESENTATION hitsPerSample=1024 milliseconds=\(milliseconds)")
    }

    private func bitmap(_ color: NSColor) throws -> CGImage {
        let rgba: [UInt8] = color == .red ? [255, 0, 0, 255] : [0, 0, 255, 255]
        let pixels = Data((0..<4).flatMap { _ in rgba })
        let provider = try #require(CGDataProvider(data: pixels as CFData))
        return try #require(CGImage(width: 2, height: 2, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 8, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    }
    private func pixel(_ view: AppIconNSView) throws -> NSColor {
        let data = try #require(view.image.image?.tiffRepresentation)
        return try #require(NSBitmapImageRep(data: data)?.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB))
    }
}
