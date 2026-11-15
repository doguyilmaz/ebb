import AppKit
import XCTest
@testable import EbbDesktop

@MainActor
enum PreferencePanelPixels {
    static func edges(in view: NSView, headings: [CGRect]) throws -> [ClosedRange<CGFloat>] {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let scaleX = CGFloat(bitmap.pixelsWide) / view.bounds.width, scaleY = CGFloat(bitmap.pixelsHigh) / view.bounds.height
        let firstHeading = try XCTUnwrap(headings.first)
        // Use the actual rendered surface color (including the bitmap's color profile).
        let panel = try XCTUnwrap(bitmap.colorAt(x: Int(firstHeading.minX * scaleX), y: Int((firstHeading.minY - 10) * scaleY))?.usingColorSpace(.deviceRGB))
        return try headings.map { heading in
            // Sample inside each panel's left padding, away from its rounded edge.
            let x = Int((heading.minX - 40) * scaleX)
            var first: Int?, last: Int?
            for y in Int((heading.minY - 40) * scaleY)..<Int((view.bounds.height - 80) * scaleY) {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                if max(abs(color.redComponent - panel.redComponent), abs(color.greenComponent - panel.greenComponent), abs(color.blueComponent - panel.blueComponent)) < 0.005 {
                    if first == nil { first = y }; last = y
                }
            }
            return (CGFloat(try XCTUnwrap(first)) / scaleY)...(CGFloat(try XCTUnwrap(last)) / scaleY)
        }
    }
}
