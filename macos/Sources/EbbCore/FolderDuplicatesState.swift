public struct FolderDuplicatesState: Codable, Sendable, Equatable {
    public let id: String
    public let path: String
    public let state: String
    public let created: String
    public let expires: String
    public let discovery: Progress?
    public let content: DuplicateProgress?
    public let inventory: FolderDuplicateInventory?
    public let result: DuplicateResult?
    public let error: String?
    public let errorCode: String?

    public init(id: String, path: String, state: String, created: String = "", expires: String = "", discovery: Progress? = nil, content: DuplicateProgress? = nil, inventory: FolderDuplicateInventory? = nil, result: DuplicateResult? = nil, error: String? = nil, errorCode: String? = nil) {
        self.id = id; self.path = path; self.state = state; self.created = created; self.expires = expires
        self.discovery = discovery; self.content = content; self.inventory = inventory; self.result = result; self.error = error
        self.errorCode = errorCode
    }
}
