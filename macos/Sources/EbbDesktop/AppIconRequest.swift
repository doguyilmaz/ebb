/// An image-cache key, never application identity or removal authority.
struct AppIconRequest: Hashable, Sendable {
    private let key: FilePathKey
    var path: String { key.path }
    let revision: String?
    let bundleID: String?
    init(path: String, revision: String? = nil, bundleID: String? = nil) {
        key = FilePathKey(path: path); self.revision = revision; self.bundleID = bundleID
    }
}
