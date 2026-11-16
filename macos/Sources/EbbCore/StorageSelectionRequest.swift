public struct StorageSelectionRequest: Encodable, Sendable {
    public let path: String
    public let expectedObjectIdentity: String?

    public init(path: String, expectedObjectIdentity: String? = nil) {
        self.path = path; self.expectedObjectIdentity = expectedObjectIdentity
    }
}
