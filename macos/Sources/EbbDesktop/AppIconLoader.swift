import AppKit
import ImageIO

actor AppIconLoader {
    static let shared = AppIconLoader()
    private var cache: [AppIconRequest: Data] = [:]
    private var order: [AppIconRequest] = []
    private let read: @Sendable (String) -> Data?

    init(read: @escaping @Sendable (String) -> Data? = AppIconLoader.thumbnail) { self.read = read }

    nonisolated static func load(_ path: String) async -> Data? { await shared.data(for: path) }
    nonisolated static func load(_ request: AppIconRequest) async -> Data? { await shared.data(for: request) }

    func data(for path: String) -> Data? { data(for: AppIconRequest(path: path)) }
    func data(for request: AppIconRequest) -> Data? {
        guard !Task.isCancelled else { return nil }
        if let cached = cache[request] { touch(request); return cached }
        guard let data = read(request.path), !Task.isCancelled else { return nil }
        if cache.count >= 256, let oldest = order.first { cache.removeValue(forKey: oldest); order.removeFirst() }
        cache[request] = data; touch(request)
        return data
    }
    private func touch(_ request: AppIconRequest) { order.removeAll { $0 == request }; order.append(request) }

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
