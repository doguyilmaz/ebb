public struct StorageSelectionRequest: Encodable, Sendable {
    public let path: String
    public let expectedObjectIdentity: String?
    public let expectedRootIdentity: String?
    public let reportLocationReason: Bool?

    public init(path: String, expectedObjectIdentity: String? = nil, expectedRootIdentity: String? = nil,
                reportLocationReason: Bool? = nil) {
        self.path = path; self.expectedObjectIdentity = expectedObjectIdentity
        self.expectedRootIdentity = expectedRootIdentity
        self.reportLocationReason = reportLocationReason
    }
}
