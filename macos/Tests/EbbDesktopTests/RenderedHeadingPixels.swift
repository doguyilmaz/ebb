import AppKit
import XCTest

@MainActor
enum RenderedHeadingPixels {
    static func paintedBands(in view: NSView, region: CGRect) throws -> Int {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: region))
        view.cacheDisplay(in: region, to: bitmap)
        let background = try XCTUnwrap(bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.deviceRGB))
        var bands = 0
        var previousRow = -3
        for row in 0..<bitmap.pixelsHigh {
            var ink = 0
            for column in 0..<bitmap.pixelsWide {
                guard let color = bitmap.colorAt(x: column, y: row)?.usingColorSpace(.deviceRGB) else { continue }
                let contrast = max(abs(color.redComponent - background.redComponent),
                    abs(color.greenComponent - background.greenComponent), abs(color.blueComponent - background.blueComponent))
                if contrast > 0.2 { ink += 1 }
            }
            if ink >= 6 {
                if row - previousRow > 2 { bands += 1 }
                previousRow = row
            }
        }
        return bands
    }

    /// Compare painted text edges, rather than Vision's approximate word boxes.
    static func leadingEdges(in view: NSView, headings: [CGRect], minimumContrast: CGFloat = 0.25) throws -> [CGFloat] {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let scaleX = CGFloat(bitmap.pixelsWide) / view.bounds.width
        let scaleY = CGFloat(bitmap.pixelsHigh) / view.bounds.height
        return try headings.map { heading in
            let region = heading.insetBy(dx: -5, dy: -3).intersection(view.bounds)
            let x0 = max(0, Int(region.minX * scaleX)), x1 = min(bitmap.pixelsWide, Int(region.maxX * scaleX))
            let y0 = max(0, Int(region.minY * scaleY)), y1 = min(bitmap.pixelsHigh, Int(region.maxY * scaleY))
            let background = try XCTUnwrap(bitmap.colorAt(x: x0, y: y0)?.usingColorSpace(.deviceRGB))
            for x in x0..<x1 {
                var ink = 0
                for y in y0..<y1 {
                    guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                    let contrast = max(abs(color.redComponent - background.redComponent), abs(color.greenComponent - background.greenComponent), abs(color.blueComponent - background.blueComponent))
                    if contrast > minimumContrast { ink += 1 }
                }
                if ink >= 3 { return CGFloat(x) / scaleX }
            }
            XCTFail("No rendered heading ink in \(region)")
            throw CocoaError(.coderReadCorrupt)
        }
    }

    /// OCR can include the adjacent SF Symbol in a Label's leading edge.
    /// The trailing painted text edge remains an unambiguous position anchor
    /// when comparing the same heading across state changes.
    static func trailingEdges(in view: NSView, headings: [CGRect], minimumContrast: CGFloat = 0.25) throws -> [CGFloat] {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let scaleX = CGFloat(bitmap.pixelsWide) / view.bounds.width
        let scaleY = CGFloat(bitmap.pixelsHigh) / view.bounds.height
        return try headings.map { heading in
            let region = heading.insetBy(dx: -5, dy: -3).intersection(view.bounds)
            let x0 = max(0, Int(region.minX * scaleX)), x1 = min(bitmap.pixelsWide, Int(region.maxX * scaleX))
            let y0 = max(0, Int(region.minY * scaleY)), y1 = min(bitmap.pixelsHigh, Int(region.maxY * scaleY))
            let background = try XCTUnwrap(bitmap.colorAt(x: x0, y: y0)?.usingColorSpace(.deviceRGB))
            for x in (x0..<x1).reversed() {
                var ink = 0
                for y in y0..<y1 {
                    guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                    let contrast = max(abs(color.redComponent - background.redComponent), abs(color.greenComponent - background.greenComponent), abs(color.blueComponent - background.blueComponent))
                    if contrast > minimumContrast { ink += 1 }
                }
                if ink >= 3 { return CGFloat(x) / scaleX }
            }
            XCTFail("No rendered heading ink in \(region)")
            throw CocoaError(.coderReadCorrupt)
        }
    }

    /// OCR locates the text; actual contrasting pixels determine its top edge.
    /// Vision's line box can include several empty pixels above an ascender.
    static func topEdges(in view: NSView, headings: [CGRect], minimumContrast: CGFloat = 0.35) throws -> [CGFloat] {
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let scaleX = CGFloat(bitmap.pixelsWide) / view.bounds.width
        let scaleY = CGFloat(bitmap.pixelsHigh) / view.bounds.height
        return try headings.map { heading in
            let region = heading.insetBy(dx: -5, dy: -6).intersection(view.bounds)
            let x0 = max(0, Int(region.minX * scaleX)), x1 = min(bitmap.pixelsWide, Int(region.maxX * scaleX))
            let y0 = max(0, Int(region.minY * scaleY)), y1 = min(bitmap.pixelsHigh, Int(region.maxY * scaleY))
            let background = try XCTUnwrap(bitmap.colorAt(x: x0, y: y0)?.usingColorSpace(.deviceRGB))
            for y in y0..<y1 {
                var ink = 0
                for x in x0..<x1 {
                    guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                    let contrast = max(abs(color.redComponent - background.redComponent), abs(color.greenComponent - background.greenComponent), abs(color.blueComponent - background.blueComponent))
                    if contrast > minimumContrast { ink += 1 }
                }
                if ink >= 6 { return CGFloat(y) / scaleY }
            }
            XCTFail("No rendered heading ink in \(region)")
            throw CocoaError(.coderReadCorrupt)
        }
    }
}
