import AppKit
import ImageIO

actor AppIconLoader {
    static let shared = AppIconLoader()
    private var cache: [String: Data] = [:]

    nonisolated static func load(_ path: String) async -> Data? { await shared.data(for: path) }

    func data(for path: String) -> Data? {
        if let cached = cache[path] { return cached }
        guard let original = NSWorkspace.shared.icon(forFile: path).tiffRepresentation,
              let source = CGImageSourceCreateWithData(original as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 192
              ] as CFDictionary),
              let data = NSBitmapImageRep(cgImage: thumbnail).representation(using: .png, properties: [:]) else { return nil }
        if cache.count >= 256 { cache.removeAll(keepingCapacity: true) }
        cache[path] = data
        return data
    }
}
