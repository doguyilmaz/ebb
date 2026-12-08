import EbbCore

enum WorkspaceMapRead {
    static func read(_ folder: String, from client: EbbClient) async throws -> DiskSlice {
        let query = DiskFormat.query("/tree", ["path": folder, "depth": "4", "maxNodes": "250", "minShare": "0"])
        let map: DiskSlice = try await client.get(query)
        guard map.root != nil, FilePathKey.matches(map.path, folder) else { throw EbbClientError.invalidResponse }
        return map
    }
}
