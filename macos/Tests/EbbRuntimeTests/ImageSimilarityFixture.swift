import AppKit
import Darwin
import EbbCore
import ImageIO
import XCTest
@testable import EbbRuntime

enum ImageSimilarityFixture {
    static func directory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-image-similarity-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
    static func image(unrelated: Bool = false) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: 640, height: 480, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        if unrelated {
            for row in 0..<12 { for column in 0..<16 {
                context.setFillColor(CGColor(gray: (row + column).isMultiple(of: 2) ? 0.1 : 0.95, alpha: 1))
                context.fill(CGRect(x: column * 40, y: row * 40, width: 40, height: 40))
            } }
        } else {
            context.setFillColor(CGColor(red: 0.22, green: 0.57, blue: 0.82, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
            context.setFillColor(CGColor(red: 0.95, green: 0.75, blue: 0.12, alpha: 1)); context.fillEllipse(in: CGRect(x: 440, y: 330, width: 90, height: 90))
            context.setFillColor(CGColor(red: 0.12, green: 0.34, blue: 0.22, alpha: 1))
            context.move(to: CGPoint(x: 0, y: 0)); context.addLine(to: CGPoint(x: 250, y: 370)); context.addLine(to: CGPoint(x: 500, y: 0)); context.closePath(); context.fillPath()
            context.setFillColor(CGColor(red: 0.24, green: 0.45, blue: 0.27, alpha: 1))
            context.move(to: CGPoint(x: 220, y: 0)); context.addLine(to: CGPoint(x: 500, y: 270)); context.addLine(to: CGPoint(x: 640, y: 0)); context.closePath(); context.fillPath()
            context.setFillColor(CGColor(red: 0.75, green: 0.25, blue: 0.16, alpha: 1)); context.fill(CGRect(x: 95, y: 35, width: 120, height: 105))
            context.setFillColor(CGColor(gray: 0.92, alpha: 1)); context.fill(CGRect(x: 115, y: 75, width: 30, height: 35))
        }
        return try XCTUnwrap(context.makeImage())
    }
    static func write(_ image: CGImage, to url: URL, jpeg: Bool = false) throws -> Data {
        let data = try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: jpeg ? .jpeg : .png, properties: jpeg ? [.compressionFactor: 0.5] : [:]))
        try data.write(to: url); return data
    }
    static func request(_ url: URL) throws -> DuplicatePreviewRequest {
        var info = stat(); XCTAssertEqual(lstat(url.path, &info), 0)
        let identity = BackgroundFileIdentity(info)
        let stamp = DuplicateFileStamp(dev: Int64(info.st_dev), ino: info.st_ino, size: info.st_size, modified: identity.modified,
            changed: identity.changed, mode: UInt32(info.st_mode & 0o777), links: UInt64(info.st_nlink))
        return .init(path: url.path, logicalBytes: UInt64(max(0, info.st_size)), modified: Int64(info.st_mtimespec.tv_sec), resultTime: "owned-similarity-fixture", stamp: stamp)
    }
    static func replacingPath(_ path: String, in request: DuplicatePreviewRequest) -> DuplicatePreviewRequest {
        .init(path: path, logicalBytes: request.logicalBytes, modified: request.modified, resultTime: request.resultTime, stamp: request.stamp)
    }
    static func observed(_ name: String, bytes: UInt64 = 1024) -> DuplicatePreviewRequest {
        .init(path: "/fixture/" + name + ".png", logicalBytes: bytes, modified: 1, resultTime: "fixture",
            stamp: .init(dev: 1, ino: 1, size: Int64(bytes), modified: 1, changed: 1, mode: 0o600, links: 1))
    }
}
