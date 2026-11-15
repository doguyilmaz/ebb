/// An image-cache key, never application identity or removal authority.
struct AppIconRequest: Hashable, Sendable {
    let path: String
    let revision: String?
    init(path: String, revision: String? = nil) { self.path = path; self.revision = revision }
}
