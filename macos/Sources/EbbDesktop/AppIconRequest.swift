/// An image-cache key, never application identity or removal authority.
struct AppIconRequest: Hashable, Sendable {
    let path: String
    let revision: String?
    let bundleID: String?
    init(path: String, revision: String? = nil, bundleID: String? = nil) {
        self.path = path; self.revision = revision; self.bundleID = bundleID
    }
}
