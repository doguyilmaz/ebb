import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateContentProgressTests: XCTestCase {
    func testStartAndPartialReadFitTheSavedSearchAndFolderWidths() throws {
        let decoder = JSONDecoder()
        let stages = [
            (#"{"phase":"sample","done":1,"total":2}"#, "Sampling files", "1 of 2 files"),
            (#"{"phase":"hash","done":0,"total":2,"totalBytes":2000000000}"#, "Comparing files", "0 B"),
            (#"{"phase":"hash","done":0,"total":2,"readBytes":500000000,"totalBytes":2000000000}"#, "Comparing files", DiskFormat.bytes(500_000_000)),
        ]
        for width in [240, 300] {
            for (json, heading, amount) in stages {
                let progress = try decoder.decode(DuplicateProgress.self, from: Data(json.utf8))
                let view = DuplicateContentProgress(progress: progress)
                    .frame(width: CGFloat(width)).padding(20).background(EbbTheme.paper)
                    .environment(\.colorScheme, .light)
                let (host, window) = AppLibraryFixture.mount(view,
                    size: CGSize(width: width + 40, height: 76), appearance: NSAppearance(named: .aqua))
                defer { window.contentView = nil }
                if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_PROGRESS_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let file = "\(width)-\(progress.phase)-\(progress.readBytes ?? 0).png"
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                        .write(to: URL(fileURLWithPath: directory).appendingPathComponent(file))
                }
                let frames = try RenderedViewText.frames(in: host, labels: [heading, amount], retryMissing: true)
                let title = try XCTUnwrap(frames[heading], "\(width)pt: \(heading)")
                let quantity = try XCTUnwrap(frames[amount], "\(width)pt: \(amount)")
                XCTAssertLessThan(title.maxX, quantity.minX)
                XCTAssertLessThanOrEqual(abs(title.midY - quantity.midY), 3)
            }
        }
    }
}
