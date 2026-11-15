import AppKit
import XCTest

@MainActor
enum RenderedViewPixels {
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
