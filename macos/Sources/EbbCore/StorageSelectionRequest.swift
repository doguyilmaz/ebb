public struct StorageSelectionRequest: Encodable, Sendable {
    public let path: String
    public let expectedObjectIdentity: String?
    public let expectedRootIdentity: String?

    public init(path: String, expectedObjectIdentity: String? = nil, expectedRootIdentity: String? = nil) {
        self.path = path; self.expectedObjectIdentity = expectedObjectIdentity
        self.expectedRootIdentity = expectedRootIdentity
    }
}
