import Foundation

public struct FileItem: Codable, Sendable, Equatable, Identifiable {
    public let path: String
    public let name: String
    public let kind: String
    public let alloc: UInt64
    public let bytes: UInt64
    public let files: Int
    public let modified: Int64
    public let findings: [String]
    public let note: String?
    public let cloudProtected: Bool
    public let ruleProtection: String?
    public let readOnlyVolume: Bool
    public let recordedIssue: String?
    public let onlineOnly: Bool

    public var usesRecordedDetails: Bool { onlineOnly || recordedIssue != nil }

    public var cleanupProtection: CleanupProtection? {
        if let recordedIssue { return .recordedEntry(recordedIssue) }
        return onlineOnly ? .onlineOnly : CleanupProtection(cloud: cloudProtected, rule: ruleProtection, readOnlyVolume: readOnlyVolume)
    }

    public var id: String { path }

    public init(path: String, name: String, kind: String, alloc: UInt64, bytes: UInt64, files: Int, modified: Int64, findings: [String] = [], note: String? = nil, cloudProtected: Bool = false, ruleProtection: String? = nil, readOnlyVolume: Bool = false, onlineOnly: Bool = false, recordedIssue: String? = nil) {
        self.path = path
        self.name = name
        self.kind = kind
        self.alloc = alloc
        self.bytes = bytes
        self.files = files
        self.modified = modified
        self.findings = findings
        self.note = note
        self.cloudProtected = cloudProtected
        self.ruleProtection = ruleProtection
        self.readOnlyVolume = readOnlyVolume
        self.recordedIssue = recordedIssue
        self.onlineOnly = onlineOnly
    }

    private enum CodingKeys: String, CodingKey { case path, name, kind, alloc, bytes, files, modified, findings, note, cloudProtected, ruleProtection, readOnlyVolume, onlineOnly, recordedIssue }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        path = try c.decode(String.self, forKey: .path)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decode(String.self, forKey: .kind)
        alloc = try c.decode(UInt64.self, forKey: .alloc)
        bytes = try c.decode(UInt64.self, forKey: .bytes)
        files = try c.decode(Int.self, forKey: .files)
        modified = try c.decode(Int64.self, forKey: .modified)
        findings = try decodeArray(String.self, from: c, forKey: .findings)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        cloudProtected = try c.decodeIfPresent(Bool.self, forKey: .cloudProtected) ?? false
        ruleProtection = try c.decodeIfPresent(String.self, forKey: .ruleProtection)
        readOnlyVolume = try c.decodeIfPresent(Bool.self, forKey: .readOnlyVolume) ?? false
        recordedIssue = try c.decodeIfPresent(String.self, forKey: .recordedIssue)
        onlineOnly = try c.decodeIfPresent(Bool.self, forKey: .onlineOnly) ?? false
    }
}
