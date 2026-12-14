import AVFoundation
import EbbCore
import ImageIO

/// Serialize decoding so a fast scroll cannot start multiple video decoders.
public actor GalleryThumbnailReader {
    private let cache = NSCache<NSData, CGImage>()
    public init() {
        cache.totalCostLimit = 16 * 1024 * 1024
        cache.countLimit = 64
    }

    public static func supports(_ item: FileItem) -> Bool {
        item.kind == "file" && item.modified > 0 && item.cleanupProtection == nil &&
            (photos.contains(suffix(item)) || movies.contains(suffix(item)))
    }

    private static let photos: Set<String> = ["jpg","jpeg","png","heic","heif","avif","webp","gif","tiff","tif","dng","cr2","cr3","nef","arw","raf","orf","rw2"]
    private static let movies: Set<String> = ["mov","mp4","m4v","mkv","avi","webm","mpg","mpeg","mts","m2ts","wmv","flv"]
    private static func suffix(_ item: FileItem) -> String { (item.path as NSString).pathExtension.lowercased() }

    public func image(for item: FileItem) -> CGImage? {
        guard !Task.isCancelled, Self.supports(item) else { return nil }
        return try? CloudFileReadPolicy.keepingFilesLocal {
            let url = URL(fileURLWithPath: item.path, isDirectory: false)
            guard url.path.utf8.elementsEqual(item.path.utf8) else { return nil }
            let file = try ArchitecturePath(path: url.deletingLastPathComponent().path)
            try file.append(url.lastPathComponent, directory: false)
            var info = stat(), fs = statfs()
            guard fstat(file.descriptor, &info) == 0, info.st_mtimespec.tv_sec == item.modified,
                  fstatfs(file.descriptor, &fs) == 0, fs.f_flags & UInt32(MNT_LOCAL) != 0 else { return nil }
            let key = Data("\(info.st_dev):\(info.st_ino):\(info.st_size):\(info.st_ctimespec.tv_sec):\(info.st_ctimespec.tv_nsec):\(item.path)".utf8) as NSData
            if let image = cache.object(forKey: key) { return image }
            try Task.checkCancellation()
            guard let image = try autoreleasepool(invoking: { try Self.decode(url, movie: Self.movies.contains(Self.suffix(item))) }) else { return nil }
            try file.validate()
            try Task.checkCancellation()
            cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
            return image
        }
    }

    private static func decode(_ url: URL, movie: Bool) throws -> CGImage? {
        if movie {
            let asset = AVURLAsset(url: url, options: [AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue])
            let reader = AVAssetImageGenerator(asset: asset)
            reader.maximumSize = CGSize(width: 440, height: 300)
            reader.appliesPreferredTrackTransform = true
            return try reader.copyCGImage(at: .zero, actualTime: nil)
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 440,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary)
    }
}
