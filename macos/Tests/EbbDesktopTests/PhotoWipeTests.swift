import AppKit
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PhotoWipeTests: XCTestCase {
    func testPairReplacesLoadingInPlaceAndCanBeDraggedInBothAppearances() async throws {
        let time = "2026-11-27T10:00:00Z"
        let request = PhotoWipeRequest(resultID: "fixture",
            reference: ImageSearchLayoutFixture.preview("/SampleDisk/Coast — original.png", index: 0, time: time),
            candidate: ImageSearchLayoutFixture.preview("/SampleDisk/Coast — edit.png", index: 2, time: time))
        let pair = try [0, 2].map { index in
            let image = try ImageSearchLayoutFixture.image(index)
            let bitmap = try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
            return DuplicatePreview(image: try XCTUnwrap(bitmap.cgImage), detail: "512 × 384")
        }
        for dark in [false, true] {
            let entered = expectation(description: "Pair load started")
            var finish: CheckedContinuation<Void, Never>?
            let (host, window) = AppLibraryFixture.mount(
                PhotoWipeComparison(request: request, available: true) { _ in
                    await withCheckedContinuation {
                        finish = $0
                        entered.fulfill()
                    }
                    return pair
                }
                .padding(20).background(EbbTheme.panel).environment(\.colorScheme, dark ? .dark : .light),
                size: CGSize(width: 630, height: 476), appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            await fulfillment(of: [entered], timeout: 3)
            defer { finish?.resume() }
            let labels = ["Reference", "Comparison", "Divider"]
            let before = try RenderedViewText.frames(in: host, labels: labels)
            XCTAssertEqual(before.count, labels.count)
            XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is PhotoWipeCanvasView })
            finish?.resume()
            finish = nil

            var canvas: PhotoWipeCanvasView?
            for _ in 0..<30 where canvas == nil {
                try await Task.sleep(for: .milliseconds(10))
                host.layoutSubtreeIfNeeded()
                canvas = AppLibraryFixture.views(host).compactMap { $0 as? PhotoWipeCanvasView }.first
            }
            let view = try XCTUnwrap(canvas)
            let layers = try XCTUnwrap(view.layer?.sublayers)
            let clipped = try XCTUnwrap(layers.dropFirst().first)
            let candidate = try XCTUnwrap(clipped.sublayers?.first)
            XCTAssertGreaterThan(view.bounds.width, 500)
            XCTAssertEqual(clipped.frame.minX, view.bounds.width / 2, accuracy: 0.5)
            let ready = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels {
                let initialFrame = try XCTUnwrap(before[label]), readyFrame = try XCTUnwrap(ready[label])
                XCTAssertEqual(initialFrame.midX, readyFrame.midX, accuracy: 2)
                XCTAssertEqual(initialFrame.midY, readyFrame.midY, accuracy: 2)
            }
            XCTAssertTrue(clipped.masksToBounds)
            XCTAssertEqual(clipped.backgroundColor, view.layer?.backgroundColor)
            XCTAssertEqual(candidate.contentsGravity, .resizeAspect)
            XCTAssertEqual(layers[0].contentsGravity, .resizeAspect)

            let point = view.convert(CGPoint(x: view.bounds.width * 0.28, y: view.bounds.midY), to: nil)
            let drag = try XCTUnwrap(NSEvent.mouseEvent(with: .leftMouseDragged, location: point, modifierFlags: [],
                timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            view.mouseDragged(with: drag)
            XCTAssertEqual(view.fraction, 0.28, accuracy: 0.003)
            XCTAssertEqual(clipped.frame.minX, view.bounds.width * 0.28, accuracy: 1)
            XCTAssertEqual(clipped.frame.minX + candidate.frame.minX, 0, accuracy: 0.5)
            XCTAssertEqual(candidate.frame.width, layers[0].frame.width, accuracy: 0.5)
            let position = 0.28.formatted(.percent)
            let after = try RenderedViewText.frames(in: host, labels: labels + [position])
            XCTAssertNotNil(after[position])
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let name = "photo-wipe-\(dark ? "dark" : "light").png"
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: directory).appendingPathComponent(name))
            }
        }
    }
}
