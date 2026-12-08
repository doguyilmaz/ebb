import AppKit
import XCTest
@testable import EbbDesktop

@MainActor
enum PreferencePanelPixels {
    static func edges(in view: NSView, headings: [CGRect]) throws -> [CGRect] {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let scaleX = CGFloat(bitmap.pixelsWide) / view.bounds.width, scaleY = CGFloat(bitmap.pixelsHigh) / view.bounds.height
        return try headings.map { heading in
            // Cross the panel above the title, then follow its empty left gutter.
            let header = Int((heading.minY - 10) * scaleY)
            let middle = Int(heading.midX * scaleX)
            let panel = try XCTUnwrap(bitmap.colorAt(x: middle, y: header)?.usingColorSpace(.deviceRGB))
            func isPanel(x: Int, y: Int) -> Bool {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { return false }
                return max(abs(color.redComponent - panel.redComponent), abs(color.greenComponent - panel.greenComponent),
                           abs(color.blueComponent - panel.blueComponent)) < 0.005
            }
            var left = middle
            var right = middle
            while left > 0 && isPanel(x: left - 1, y: header) { left -= 1 }
            while right + 1 < bitmap.pixelsWide && isPanel(x: right + 1, y: header) { right += 1 }
            let gutter = left + Int(16 * scaleX)
            XCTAssertLessThan(gutter, right)
            var first = header
            var last = header
            while first > 0 && isPanel(x: gutter, y: first - 1) { first -= 1 }
            while last + 1 < bitmap.pixelsHigh && isPanel(x: gutter, y: last + 1) { last += 1 }
            return CGRect(x: CGFloat(left) / scaleX, y: CGFloat(first) / scaleY,
                          width: CGFloat(right - left + 1) / scaleX, height: CGFloat(last - first + 1) / scaleY)
        }
    }
}
