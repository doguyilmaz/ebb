import AppKit
import XCTest

@MainActor
func renderFixture(_ view: NSView, name: String) throws {
    guard let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] else { return }
    view.layoutSubtreeIfNeeded()
    let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
}
