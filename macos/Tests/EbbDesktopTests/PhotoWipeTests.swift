import AppKit
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PhotoWipeTests: XCTestCase {
    func testReadyDividerFocusAcceptsArrowAndBoundaryKeys() async throws {
        let time = "2026-11-27T10:00:00Z"
        let request = PhotoWipeRequest(resultID: "keyboard",
            reference: ImageSearchLayoutFixture.preview("/SampleDisk/North/Coast.png", index: 0, time: time),
            candidate: ImageSearchLayoutFixture.preview("/SampleDisk/South/Coast.png", index: 2, time: time))
        let pair = try [0, 2].map { index in
            let image = try ImageSearchLayoutFixture.image(index)
            let bitmap = try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
            return DuplicatePreview(image: try XCTUnwrap(bitmap.cgImage), detail: "512 × 384")
        }
        let (host, window) = AppLibraryFixture.mount(PhotoWipeComparison(request: request, available: true) { _ in pair },
            size: CGSize(width: 630, height: 476))
        defer { window.contentView = nil }
        var canvas: PhotoWipeCanvasView?
        for _ in 0..<50 where canvas == nil {
            try await Task.sleep(for: .milliseconds(10))
            host.layoutSubtreeIfNeeded()
            canvas = AppLibraryFixture.views(host).compactMap { $0 as? PhotoWipeCanvasView }.first
        }
        let view = try XCTUnwrap(canvas)
        let slider = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSlider }.first)
        XCTAssertTrue(window.makeFirstResponder(slider))
        XCTAssertTrue(window.firstResponder === slider)
        for (keyCode, chars, fraction) in [(124, "\u{f703}", 0.55), (123, "\u{f702}", 0.5), (115, "\u{f729}", 0), (119, "\u{f72b}", 1)] {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: chars, charactersIgnoringModifiers: chars,
                isARepeat: false, keyCode: UInt16(keyCode)))
            window.firstResponder?.keyDown(with: event)
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(slider.doubleValue, fraction, accuracy: 0.001)
            XCTAssertEqual(view.fraction, fraction, accuracy: 0.001)
        }
    }

    func testPairReplacesLoadingInPlaceAndCanBeDraggedInBothAppearances() async throws {
        let time = "2026-11-27T10:00:00Z"
        let common = "/SampleDisk/Client Archive for Coastal Documentary"
        let suffix = "/International Production Files/Quarterly Print and Digital Delivery/Coast Final.png"
        let request = PhotoWipeRequest(resultID: "fixture",
            reference: ImageSearchLayoutFixture.preview(common + "/Archive North" + suffix, index: 0, time: time),
            candidate: ImageSearchLayoutFixture.preview(common + "/Archive South" + suffix, index: 2, time: time))
        let referenceSize = "6048 × 4024"
        let candidateSize = "1280 × 854"
        let pair = try [0, 2].map { index in
            let image = try ImageSearchLayoutFixture.image(index)
            let bitmap = try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
            return DuplicatePreview(image: try XCTUnwrap(bitmap.cgImage), detail: index == 0 ? referenceSize : candidateSize)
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
            let labels = ["Reference", "Comparison", "Divider", "Archive North", "Archive South"]
            let before = try RenderedViewText.frames(in: host, labels: labels)
            let sizes = ["6048", "4024 px", "1280", "854 px"]
            XCTAssertTrue(try RenderedViewText.frames(in: host, labels: sizes).isEmpty)
            XCTAssertEqual(before.count, labels.count)
            if let north = before["Archive North"], let south = before["Archive South"] {
                XCTAssertEqual(north.midY, south.midY, accuracy: 2)
                XCTAssertLessThan(north.maxX, south.minX)
            }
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
                guard let initialFrame = before[label] else { continue }
                let readyFrame = try XCTUnwrap(ready[label])
                XCTAssertEqual(initialFrame.midX.rounded(), readyFrame.midX.rounded(), accuracy: 2)
                XCTAssertEqual(initialFrame.midY, readyFrame.midY, accuracy: 2)
            }
            XCTAssertEqual(ready.count, labels.count)
            let resolution = try RenderedViewText.frames(in: host, labels: sizes)
            XCTAssertEqual(resolution.count, sizes.count)
            let referenceFrame = try XCTUnwrap(resolution["6048"])
            let candidateFrame = try XCTUnwrap(resolution["1280"])
            XCTAssertLessThan(referenceFrame.maxX, candidateFrame.minX)
            XCTAssertEqual(referenceFrame.midY, candidateFrame.midY, accuracy: 2)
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
