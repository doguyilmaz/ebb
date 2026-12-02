import AppKit
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateImageInspectionTests: XCTestCase {
    private func image(_ width: Int = 768, _ height: Int = 512) throws -> NSImage {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let image = NSImage(size: NSSize(width: width, height: height)); image.addRepresentation(bitmap)
        return image
    }

    private func mount(_ image: NSImage, size: NSSize = NSSize(width: 400, height: 240)) -> (DuplicateImageInspectionView, NSWindow) {
        _ = NSApplication.shared
        let view = DuplicateImageInspectionView(frame: NSRect(origin: .zero, size: size))
        let window = NSWindow(contentRect: view.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view
        view.configure(image: image, role: "Kept copy")
        window.layoutIfNeeded(); view.layoutSubtreeIfNeeded()
        return (view, window)
    }

    func testLandscapePortraitAndSmallPreviewsFitWithoutOuterScrolling() throws {
        for size in [NSSize(width: 768, height: 512), NSSize(width: 512, height: 768), NSSize(width: 32, height: 32)] {
            let (view, window) = mount(try image(Int(size.width), Int(size.height)))
            defer { window.contentView = nil }
            let scroll = view.scroll, visible = scroll.contentView.bounds
            XCTAssertTrue(scroll.isFitted)
            XCTAssertLessThanOrEqual(size.width * scroll.magnification, scroll.contentSize.width + 1)
            XCTAssertLessThanOrEqual(size.height * scroll.magnification, scroll.contentSize.height + 1)
            XCTAssertLessThanOrEqual(scroll.magnification, 1, "Fit must not invent detail by enlarging a small preview")
            XCTAssertEqual(visible.midX, size.width / 2, accuracy: 1)
            XCTAssertEqual(visible.midY, size.height / 2, accuracy: 1)
            XCTAssertEqual(scroll.frame, view.bounds)
            XCTAssertFalse(view.zoomOut.isEnabled)
            XCTAssertTrue(view.zoomIn.isEnabled)
        }
    }

    func testReopenedPhotoRestoresZoomAndPanAndFitClearsTheBookmark() throws {
        let photo = try image()
        let bookmark = PhotoInspectionBookmark()
        let (first, firstWindow) = mount(photo)
        first.bindViewport(nil, bookmark: bookmark)
        first.scroll.zoom(by: 3)
        first.scroll.pan(by: NSSize(width: 38, height: 19))
        let position = try XCTUnwrap(bookmark.position)
        XCTAssertEqual(position.zoom, 3, accuracy: 0.01)
        XCTAssertNotEqual(position.center, CGPoint(x: 0.5, y: 0.5))
        DuplicatePreviewCanvas.dismantleNSView(first, coordinator: ())
        firstWindow.contentView = nil

        let (second, secondWindow) = mount(photo)
        defer { secondWindow.contentView = nil }
        var reads = 0
        second.configure(image: photo, role: "Kept copy", inspect: { reads += 1 })
        second.bindViewport(nil, bookmark: bookmark)
        second.layoutSubtreeIfNeeded()
        let restored = try XCTUnwrap(second.scroll.inspectionPosition)
        XCTAssertEqual(restored.zoom, position.zoom, accuracy: 0.01)
        XCTAssertEqual(restored.center.x, position.center.x, accuracy: 0.002)
        XCTAssertEqual(restored.center.y, position.center.y, accuracy: 0.002)
        XCTAssertEqual(reads, 0)
        second.scroll.fitPreview()
        XCTAssertNil(bookmark.position)
    }

    func testZoomAndPanKeepTheCardFrameAndClampDocumentEdges() throws {
        let (view, window) = mount(try image())
        defer { window.contentView = nil }
        let frame = view.frame, viewport = view.scroll.frame, controls = view.fit.frame
        let scroll = view.scroll
        let center = NSPoint(x: scroll.contentView.bounds.midX, y: scroll.contentView.bounds.midY)
        scroll.zoom(by: 3)
        XCTAssertFalse(scroll.isFitted)
        XCTAssertEqual(scroll.contentView.bounds.midX, center.x, accuracy: 1)
        XCTAssertEqual(scroll.contentView.bounds.midY, center.y, accuracy: 1)
        scroll.pan(by: NSSize(width: 10_000, height: 10_000))
        XCTAssertLessThanOrEqual(scroll.contentView.bounds.maxX, scroll.previewImage.frame.maxX + 1)
        XCTAssertLessThanOrEqual(scroll.contentView.bounds.maxY, scroll.previewImage.frame.maxY + 1)
        scroll.pan(by: NSSize(width: -20_000, height: -20_000))
        XCTAssertGreaterThanOrEqual(scroll.contentView.bounds.minX, -1)
        XCTAssertGreaterThanOrEqual(scroll.contentView.bounds.minY, -1)
        XCTAssertEqual(view.frame, frame)
        XCTAssertEqual(scroll.frame, viewport)
        XCTAssertEqual(view.fit.frame, controls)
        XCTAssertTrue(view.zoomOut.isEnabled)
        XCTAssertNotEqual(view.fit.title, "Fit")
    }

    func testLinkedPhotoInspectionFollowsEitherPaneWithoutMovingItsFrame() throws {
        let photo = try image()
        let (kept, keptWindow) = mount(photo)
        let (compared, comparedWindow) = mount(photo)
        defer { keptWindow.contentView = nil; comparedWindow.contentView = nil }
        let a = DuplicatePreviewRequest(path: "/fixture/kept.png", logicalBytes: 100, modified: 1, resultTime: "scan")
        let b = DuplicatePreviewRequest(path: "/fixture/copied.png", logicalBytes: 100, modified: 1, resultTime: "scan")
        let link = DuplicateImageViewportLink()
        kept.bindViewport(link, request: a); compared.bindViewport(link, request: b)
        var detailRequests = 0
        compared.scroll.inspect = { detailRequests += 1 }
        let frames = [kept.frame, compared.frame, kept.fit.frame, compared.fit.frame]
        link.link(keeping: a, compared: b)
        XCTAssertEqual(detailRequests, 0)
        kept.scroll.zoom(by: 3)
        kept.scroll.pan(by: NSSize(width: 80, height: -40))
        try assertSamePosition(kept, compared)
        XCTAssertEqual(detailRequests, 1, "Panning should not request a second detailed preview")
        XCTAssertFalse(compared.scroll.isFitted)
        compared.scroll.pan(by: NSSize(width: -50, height: 65))
        try assertSamePosition(compared, kept)
        kept.layoutSubtreeIfNeeded(); compared.layoutSubtreeIfNeeded()
        XCTAssertEqual([kept.frame, compared.frame, kept.fit.frame, compared.fit.frame], frames)
        compared.scroll.fitPreview()
        XCTAssertTrue(kept.scroll.isFitted && compared.scroll.isFitted)
        link.unlink()
        kept.scroll.zoom(by: 2)
        XCTAssertFalse(kept.scroll.isFitted)
        XCTAssertTrue(compared.scroll.isFitted)
    }

    func testLateAndReplacedViewportsOnlyReceiveTheActivePairsPosition() throws {
        let photo = try image()
        let size = NSSize(width: 400, height: 240)
        let (kept, window) = mount(photo)
        defer { window.contentView = nil }
        let a = DuplicatePreviewRequest(path: "/fixture/kept.png", logicalBytes: 100, modified: 1, resultTime: "scan")
        let b = DuplicatePreviewRequest(path: "/fixture/copied.png", logicalBytes: 100, modified: 1, resultTime: "scan")
        let c = DuplicatePreviewRequest(path: "/fixture/third.png", logicalBytes: 100, modified: 1, resultTime: "scan")
        let link = DuplicateImageViewportLink()
        kept.bindViewport(link, request: a)
        link.link(keeping: a, compared: b)
        kept.scroll.zoom(by: 3)
        kept.scroll.pan(by: NSSize(width: 60, height: 40))

        let late = DuplicateImageInspectionView(frame: .zero)
        late.configure(image: photo, role: "Comparison copy")
        late.bindViewport(link, request: b)
        late.setFrameSize(size); late.layoutSubtreeIfNeeded()
        try assertSamePosition(kept, late)

        let (replacement, replacementWindow) = mount(photo)
        defer { replacementWindow.contentView = nil }
        replacement.bindViewport(link, request: b)
        late.bindViewport(nil)
        kept.scroll.pan(by: NSSize(width: -20, height: -30))
        try assertSamePosition(kept, replacement)
        let previous = replacement.scroll.inspectionPosition

        link.link(keeping: a, compared: c)
        kept.scroll.fitPreview()
        XCTAssertEqual(replacement.scroll.inspectionPosition, previous)
        replacement.bindViewport(nil)
        XCTAssertNil(replacement.scroll.inspectionChanged)
    }

    func testDifferentImageShapesUseRelativeZoomAndCenter() throws {
        let (reference, referenceWindow) = mount(try image(768, 512))
        let (candidate, candidateWindow) = mount(try image(512, 768))
        defer { referenceWindow.contentView = nil; candidateWindow.contentView = nil }
        let first = DuplicatePreviewRequest(path: "/fixture/reference.png", logicalBytes: 100, modified: 1, resultTime: "search")
        let second = DuplicatePreviewRequest(path: "/fixture/candidate.png", logicalBytes: 200, modified: 1, resultTime: "search")
        let link = DuplicateImageViewportLink()
        reference.bindViewport(link, request: first)
        candidate.bindViewport(link, request: second)
        link.link(keeping: first, compared: second)
        reference.scroll.zoom(by: 4)
        reference.scroll.pan(by: NSSize(width: 65, height: 80))
        try assertSamePosition(reference, candidate)
        XCTAssertNotEqual(reference.scroll.magnification, candidate.scroll.magnification)
    }

    private func assertSamePosition(_ first: DuplicateImageInspectionView, _ second: DuplicateImageInspectionView,
                                    file: StaticString = #filePath, line: UInt = #line) throws {
        let a = try XCTUnwrap(first.scroll.inspectionPosition, file: file, line: line)
        let b = try XCTUnwrap(second.scroll.inspectionPosition, file: file, line: line)
        XCTAssertEqual(a.zoom, b.zoom, accuracy: 0.0001, file: file, line: line)
        XCTAssertEqual(a.center.x, b.center.x, accuracy: 0.002, file: file, line: line)
        XCTAssertEqual(a.center.y, b.center.y, accuracy: 0.002, file: file, line: line)
    }

    func testFitAfterInspectionRestoresCenterAndRepeatedUpdatesRetainInspection() throws {
        let original = try image()
        let (view, window) = mount(original)
        defer { window.contentView = nil }
        let scroll = view.scroll
        scroll.zoom(by: 3)
        scroll.pan(by: NSSize(width: 70, height: 30))
        let position = scroll.contentView.bounds, scale = scroll.magnification
        view.configure(image: original, role: "Comparison copy")
        view.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds, position)
        XCTAssertEqual(scroll.magnification, scale)
        XCTAssertEqual(view.fit.accessibilityLabel(), "Fit preview · Comparison copy")
        XCTAssertTrue(scroll.previewImage.image === original)
        scroll.fitPreview()
        XCTAssertTrue(scroll.isFitted)
        XCTAssertEqual(scroll.contentView.bounds.midX, 384, accuracy: 1)
        XCTAssertEqual(scroll.contentView.bounds.midY, 256, accuracy: 1)
        XCTAssertEqual(view.fit.title, "Fit")
    }

    func testDifferentImageOrPDFPageResetsThePreviousInspection() throws {
        let (view, window) = mount(try image())
        defer { window.contentView = nil }
        view.scroll.zoom(by: 4)
        view.scroll.pan(by: NSSize(width: 100, height: 100))
        let next = try image(512, 768)
        view.configure(image: next, role: "Kept copy")
        view.layoutSubtreeIfNeeded()
        XCTAssertTrue(view.scroll.isFitted)
        XCTAssertTrue(view.scroll.previewImage.image === next)
        XCTAssertEqual(view.scroll.contentView.bounds.midX, 256, accuracy: 1)
        XCTAssertEqual(view.scroll.contentView.bounds.midY, 384, accuracy: 1)
    }

    func testResizeRefitsOrPreservesAnInspectedPointWithoutMovingControlsOutside() throws {
        let (view, window) = mount(try image())
        defer { window.contentView = nil }
        for fitted in [true, false] {
            if !fitted { view.scroll.zoom(by: 3) }
            for size in [NSSize(width: 560, height: 280), NSSize(width: 300, height: 110), NSSize(width: 400, height: 240)] {
                let center = NSPoint(x: view.scroll.contentView.bounds.midX, y: view.scroll.contentView.bounds.midY)
                view.setFrameSize(size); view.layoutSubtreeIfNeeded()
                if fitted {
                    XCTAssertEqual(view.scroll.magnification, view.scroll.fittedMagnification, accuracy: 0.00001)
                } else {
                    XCTAssertEqual(view.scroll.contentView.bounds.midX, center.x, accuracy: 1)
                    XCTAssertEqual(view.scroll.contentView.bounds.midY, center.y, accuracy: 1)
                }
                for button in [view.zoomIn, view.zoomOut, view.fit] {
                    XCTAssertTrue(view.bounds.contains(button.convert(button.bounds, to: view)))
                    XCTAssertGreaterThan(button.frame.width, 0)
                }
            }
        }
    }

    func testMagnificationIsBoundedAndInvalidInputDoesNotChangeIt() throws {
        let (view, window) = mount(try image())
        defer { window.contentView = nil }
        view.scroll.zoom(by: 1_000)
        XCTAssertEqual(view.scroll.magnification, 4)
        XCTAssertFalse(view.zoomIn.isEnabled)
        for factor: CGFloat in [.nan, .infinity, -.infinity, 0, -1] { view.scroll.zoom(by: factor) }
        view.scroll.pan(by: NSSize(width: CGFloat.infinity, height: CGFloat.nan))
        XCTAssertEqual(view.scroll.magnification, 4)
        view.scroll.zoom(by: 0.000001)
        XCTAssertTrue(view.scroll.isFitted)
        XCTAssertEqual(view.scroll.magnification, view.scroll.fittedMagnification, accuracy: 0.00001)
    }

    func testKeyboardInspectionOnlyChangesTheNativeViewport() throws {
        let (view, window) = mount(try image())
        defer { window.contentView = nil }
        let click = try XCTUnwrap(NSEvent.mouseEvent(with: .leftMouseDown, location: NSPoint(x: 200, y: 120),
            modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
            eventNumber: 1, clickCount: 1, pressure: 1))
        view.scroll.previewImage.mouseDown(with: click)
        XCTAssertTrue(window.firstResponder === view.scroll.previewImage, "Clicking the image must focus the document for keyboard inspection")
        for (key, fitted) in [("+", false), ("0", true), ("=", false), ("-", true)] {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0))
            window.firstResponder?.keyDown(with: event)
            XCTAssertEqual(view.scroll.isFitted, fitted)
        }
    }

    func testCanvasAndDecodedImageAreReleasedAfterTeardown() throws {
        weak var retainedView: DuplicateImageInspectionView?
        weak var retainedImage: NSImage?
        try autoreleasepool {
            let image = try image()
            let (view, window) = mount(image)
            retainedView = view; retainedImage = image
            view.scroll.zoom(by: 2)
            window.contentView = nil
        }
        XCTAssertNil(retainedView)
        XCTAssertNil(retainedImage)
    }

    func testDetailUpgradePreservesDocumentScalePositionAndControlsWithoutRequestingReadsDuringLayout() throws {
        let initial = try image(), identity = UUID()
        let (view, window) = mount(initial)
        defer { window.contentView = nil }
        var requests = 0
        view.configure(image: initial, role: "Kept copy", contentID: identity, inspect: { requests += 1 })
        view.layoutSubtreeIfNeeded(); view.scroll.fitPreview()
        XCTAssertEqual(requests, 0, "Layout and Fit must not perform an implicit detail read")
        view.scroll.zoom(by: 3); view.scroll.pan(by: NSSize(width: 70, height: 30))
        XCTAssertEqual(requests, 1)
        let frame = view.scroll.previewImage.frame, position = view.scroll.contentView.bounds
        let scale = view.scroll.magnification, title = view.fit.title
        let detail = try image(2048, 1365)
        view.configure(image: detail, role: "Kept copy", contentID: identity, inspect: { requests += 1 })
        view.layoutSubtreeIfNeeded()
        XCTAssertTrue(view.scroll.previewImage.image === detail)
        XCTAssertEqual(view.scroll.previewImage.frame, frame)
        XCTAssertEqual(view.scroll.contentView.bounds, position)
        XCTAssertEqual(view.scroll.magnification, scale)
        XCTAssertEqual(view.fit.title, title); XCTAssertEqual(requests, 1)
        view.configure(image: detail, role: "Kept copy", contentID: UUID())
        view.layoutSubtreeIfNeeded()
        XCTAssertTrue(view.scroll.isFitted, "Another page resets inspection even with a reused image object")
        XCTAssertLessThanOrEqual(view.scroll.previewImage.frame.width, 768)
    }

    func testDismantleReleasesDetailedBitmapAndCallbackEvenIfTheNativeViewIsReused() throws {
        let view = DuplicateImageInspectionView(frame: NSRect(x: 0, y: 0, width: 400, height: 240))
        weak var retainedImage: NSImage?
        weak var retainedOwner: NSObject?
        try autoreleasepool {
            let detailed = try image(2048, 1365), owner = NSObject()
            retainedImage = detailed; retainedOwner = owner
            view.configure(image: detailed, role: "Kept copy", contentID: UUID(), inspect: { _ = owner.description })
        }
        XCTAssertNotNil(retainedImage); XCTAssertNotNil(retainedOwner)
        autoreleasepool { DuplicatePreviewCanvas.dismantleNSView(view, coordinator: ()) }
        XCTAssertNil(retainedImage); XCTAssertNil(retainedOwner)
        XCTAssertNil(view.scroll.previewImage.image)
    }
}
