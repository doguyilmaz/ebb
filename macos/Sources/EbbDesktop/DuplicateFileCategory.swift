import EbbCore
import Foundation

/// A filename-based browsing aid. Exact-content proof always comes from the engine.
enum DuplicateFileCategory: String, CaseIterable, Identifiable {
    case all, images, pdfs, other
    var id: Self { self }
    var title: String {
        switch self { case .all: return "All"; case .images: return "Images"; case .pdfs: return "PDFs"; case .other: return "Other" }
    }
    private static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "gif", "bmp", "webp", "avif", "dng", "raw", "cr2", "cr3", "nef", "arw", "svg", "ico", "icns", "psd"]
    static func category(path: String) -> Self {
        let ext = (path as NSString).pathExtension.lowercased()
        if ext == "pdf" { return .pdfs }
        return imageExtensions.contains(ext) ? .images : .other
    }
    func includes(_ group: DuplicateGroup) -> Bool {
        self == .all || group.copies.contains { Self.category(path: $0.path) == self }
    }
    var symbol: String {
        switch self { case .all: return "doc.on.doc"; case .images: return "photo"; case .pdfs: return "doc.richtext"; case .other: return "doc" }
    }
}
