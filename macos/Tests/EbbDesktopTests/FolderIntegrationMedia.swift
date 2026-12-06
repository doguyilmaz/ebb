import AppKit
import Foundation
import XCTest

enum FolderIntegrationMedia {
    static func files(side: Int = 768) throws -> [(String, Data)] {
        let row = side * 4
        var bytes = Data(count: side * row), value: UInt32 = 0x13f67a91
        bytes.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
            for pixel in 0..<(side * side) {
                for channel in 0..<3 {
                    value ^= value << 13; value ^= value >> 17; value ^= value << 5
                    buffer[pixel * 4 + channel] = UInt8(truncatingIfNeeded: value)
                }
                buffer[pixel * 4 + 3] = 255
            }
        }
        let provider = try XCTUnwrap(CGDataProvider(data: bytes as CFData))
        let image = try XCTUnwrap(CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let png = try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        let pdf = NSMutableData(), consumer = try XCTUnwrap(CGDataConsumer(data: pdf))
        var box = CGRect(x: 0, y: 0, width: side, height: side)
        let context = try XCTUnwrap(CGContext(consumer: consumer, mediaBox: &box, nil))
        for page in 0..<2 {
            context.beginPDFPage(nil); context.draw(image, in: box)
            context.setFillColor(CGColor(gray: page == 0 ? 0 : 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: side, height: 80))
            context.endPDFPage()
        }
        context.closePDF()
        return [("png", png), ("pdf", pdf as Data)]
    }
}
