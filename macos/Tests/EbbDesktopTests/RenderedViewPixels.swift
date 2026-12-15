import AppKit
import XCTest

@MainActor
enum RenderedViewPixels {
    static func bytes(in view: NSView, region: CGRect) throws -> Data {
        try bytes(in: render(view), pointSize: view.bounds.size, topRect: bitmapRect(region, in: view))
    }

    static func inkBounds(in view: NSView, region: CGRect) throws -> CGRect {
        try inkMetrics(in: view, region: region).bounds
    }

    // Vision can return overlapping word boxes for separate controls on one line.
    static func horizontalInkGap(in view: NSView, from left: CGRect, to right: CGRect) throws -> CGFloat {
        guard left.midX < right.midX else { return 0 }
        let line = left.union(right).insetBy(dx: 0, dy: -4)
        let band = CGRect(x: left.midX, y: line.minY, width: right.midX - left.midX, height: line.height)
        return try inkMetrics(in: view, region: band).widestGap
    }

    private static func inkMetrics(in view: NSView, region: CGRect) throws -> (bounds: CGRect, widestGap: CGFloat) {
        let bitmap = try render(view)
        let visible = region.intersection(view.bounds)
        guard !visible.isEmpty else { throw NSError(domain: "RenderedViewPixels", code: 2) }
        let rect = bitmapRect(visible, in: view)
        let scaleX = CGFloat(bitmap.pixelsWide) / view.bounds.width
        let scaleY = CGFloat(bitmap.pixelsHigh) / view.bounds.height
        let left = Int(rect.minX * scaleX), right = Int(rect.maxX * scaleX)
        let top = Int(rect.minY * scaleY), bottom = Int(rect.maxY * scaleY)
        let background = try XCTUnwrap(bitmap.colorAt(x: left, y: top)?.usingColorSpace(.deviceRGB))
        var ink = CGRect.null
        var previousColumn: Int?
        var widestGap = 0
        for x in left..<right {
            for y in top..<bottom {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                let difference = max(abs(color.redComponent - background.redComponent),
                                     abs(color.greenComponent - background.greenComponent),
                                     abs(color.blueComponent - background.blueComponent))
                guard difference > 0.25 else { continue }
                if let previousColumn { widestGap = max(widestGap, x - previousColumn - 1) }
                previousColumn = x
                ink = ink.union(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
        guard !ink.isNull else {
            throw NSError(domain: "RenderedViewPixels", code: 1, userInfo: [NSLocalizedDescriptionKey: "No visible ink in the render region"])
        }
        let measured = CGRect(x: ink.minX / scaleX, y: ink.minY / scaleY, width: ink.width / scaleX, height: ink.height / scaleY)
        return (bitmapRect(measured, in: view), CGFloat(widestGap) / scaleX)
    }

    private static func render(_ view: NSView) throws -> NSBitmapImageRep {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap
    }

    private static func bitmapRect(_ rect: CGRect, in view: NSView) -> CGRect {
        view.isFlipped ? rect : CGRect(x: rect.minX, y: view.bounds.height - rect.maxY, width: rect.width, height: rect.height)
    }

    static func bytes(in bitmap: NSBitmapImageRep, pointSize: CGSize, topRect: CGRect) throws -> Data {
        let source = try XCTUnwrap(bitmap.bitmapData)
        XCTAssertFalse(bitmap.isPlanar); XCTAssertEqual(bitmap.bitsPerPixel % 8, 0)
        let scaleX = CGFloat(bitmap.pixelsWide) / pointSize.width, scaleY = CGFloat(bitmap.pixelsHigh) / pointSize.height
        let left = max(0, Int(topRect.minX * scaleX)), right = min(bitmap.pixelsWide, Int(topRect.maxX * scaleX))
        let top = max(0, Int(topRect.minY * scaleY)), bottom = min(bitmap.pixelsHigh, Int(topRect.maxY * scaleY))
        let stride = bitmap.bitsPerPixel / 8
        guard right >= left, bottom >= top, stride > 0 else { throw NSError(domain: "RenderedViewPixels", code: 2) }
        var result = Data()
        for row in top..<bottom { result.append(source.advanced(by: row * bitmap.bytesPerRow + left * stride), count: (right - left) * stride) }
        return result
    }
    // Read the existing render, without altering its colors or geometry.
    static func firstInkRow(in view: NSView, topRect: CGRect, contrast: CGFloat = 0.05) throws -> CGFloat {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let scaleX = CGFloat(bitmap.pixelsWide) / view.bounds.width
        let scaleY = CGFloat(bitmap.pixelsHigh) / view.bounds.height
        let left = max(0, Int(topRect.minX * scaleX)), right = min(bitmap.pixelsWide, Int(topRect.maxX * scaleX))
        let top = max(0, Int(topRect.minY * scaleY)), bottom = min(bitmap.pixelsHigh, Int(topRect.maxY * scaleY))
        let background = try XCTUnwrap(bitmap.colorAt(x: left, y: top)?.usingColorSpace(.deviceRGB))
        for y in top..<bottom {
            for x in left..<right {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                let difference = max(abs(color.redComponent - background.redComponent), abs(color.greenComponent - background.greenComponent), abs(color.blueComponent - background.blueComponent))
                if difference > contrast { return CGFloat(y) / scaleY }
            }
        }
        throw NSError(domain: "RenderedViewPixels", code: 1, userInfo: [NSLocalizedDescriptionKey: "No visible ink in the render region"])
    }
}
