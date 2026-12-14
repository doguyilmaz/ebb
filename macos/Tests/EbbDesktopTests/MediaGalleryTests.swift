import AppKit
import EbbCore
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class MediaGalleryTests: XCTestCase {
    private func item(_ url: URL, modified: Int64, cloud: Bool = false, offline: Bool = false) -> FileItem {
        FileItem(path: url.path, name: url.lastPathComponent, kind: "file", alloc: 124_000_000,
                 bytes: 124_000_000, files: 1, modified: modified, cloudProtected: cloud, onlineOnly: offline)
    }

    private func timestamp(_ url: URL) throws -> Int64 {
        Int64(try XCTUnwrap(url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate).timeIntervalSince1970)
    }

    func testBoundedLocalImagesAndProtectedFiles() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let reader = GalleryThumbnailReader()
        var items = [FileItem]()
        for (index, name) in ["Dusk", "Tide", "Forest", "Warm light"].enumerated() {
            let file = root.appendingPathComponent(name + ".png")
            let size = NSSize(width: 960, height: 640)
            let image = NSImage(size: size, flipped: false) { rect in
                let color = NSColor(calibratedHue: [0.72, 0.53, 0.42, 0.04][index], saturation: 0.8, brightness: 0.9, alpha: 1)
                NSGradient(starting: color, ending: .black)?.draw(in: rect, angle: 55)
                for n in 1...7 {
                    NSColor.white.withAlphaComponent(0.09).setFill()
                    NSBezierPath(ovalIn: rect.insetBy(dx: CGFloat(42*n), dy: CGFloat(42*n))).fill()
                }
                return true
            }
            let rep = NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation))
            try XCTUnwrap(rep?.representation(using: .png, properties: [:])).write(to: file)
            items.append(item(file, modified: try timestamp(file)))
        }
        let first = try XCTUnwrap(items.first)
        let preview = await reader.image(for: first)
        XCTAssertLessThanOrEqual(try XCTUnwrap(preview).width, 440)
        // NSCache may evict even between consecutive reads under memory pressure.
        let repeated = await reader.image(for: first)
        let pixels = try XCTUnwrap(preview?.dataProvider?.data) as Data
        XCTAssertEqual(try XCTUnwrap(repeated?.dataProvider?.data) as Data, pixels)
        let url = URL(fileURLWithPath: first.path)
        let link = root.appendingPathComponent("link.png")
        try fm.createSymbolicLink(at: link, withDestinationURL: url)
        for unsafe in [item(url, modified: first.modified - 1), item(url, modified: first.modified, cloud: true),
                       item(url, modified: first.modified, offline: true), item(link, modified: first.modified)] {
            let skipped = await reader.image(for: unsafe)
            XCTAssertNil(skipped)
        }
        if let path = ProcessInfo.processInfo.environment["EBB_QA_TEST_MOVIE"] {
            let movie = URL(fileURLWithPath: path)
            let video = item(movie, modified: try timestamp(movie))
            let frame = await reader.image(for: video)
            XCTAssertLessThanOrEqual(try XCTUnwrap(frame).width, 440)
            items.append(video)
        }
        let gallery = LargeFileGallery(items: items, allowsLive: true, selection: .constant([first.path]), inspect: { _ in })
        let (host, window) = AppLibraryFixture.mount(gallery.background(EbbTheme.paper), size: CGSize(width: 1112, height: 280),
                                                     appearance: NSAppearance(named: .darkAqua))
        defer { window.contentView = nil }
        if ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] != nil {
            try await Task.sleep(nanoseconds: 450_000_000)
            try renderFixture(host, name: "media-gallery")
        }

        // A different file at the same path can have the same second-resolution scan stamp.
        let replacement = try XCTUnwrap(items.dropFirst().first)
        try Data(contentsOf: URL(fileURLWithPath: replacement.path)).write(to: url, options: .atomic)
        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: TimeInterval(first.modified))],
                             ofItemAtPath: first.path)
        let updated = await reader.image(for: first)
        XCTAssertNotEqual(try XCTUnwrap(updated?.dataProvider?.data) as Data, pixels)
    }
}
