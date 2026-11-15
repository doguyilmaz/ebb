import AppKit
import ImageIO

actor AppIconLoader {
    static let shared = AppIconLoader()
    private var cache: [String: Data] = [:]
    private let read: @Sendable (String) -> Data?

    init(read: @escaping @Sendable (String) -> Data? = AppIconLoader.thumbnail) { self.read = read }

    nonisolated static func load(_ path: String) async -> Data? { await shared.data(for: path) }

    func data(for path: String) -> Data? {
        guard !Task.isCancelled else { return nil }
        if let cached = cache[path] { return cached }
        guard let data = read(path), !Task.isCancelled else { return nil }
        if cache.count >= 256 { cache.removeAll(keepingCapacity: true) }
        cache[path] = data
        return data
    }

    nonisolated private static func thumbnail(_ path: String) -> Data? {
        guard let original = NSWorkspace.shared.icon(forFile: path).tiffRepresentation,
              let source = CGImageSourceCreateWithData(original as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 192
              ] as CFDictionary),
              let data = NSBitmapImageRep(cgImage: thumbnail).representation(using: .png, properties: [:]) else { return nil }
        return data
    }
}
