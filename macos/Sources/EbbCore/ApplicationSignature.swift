import Foundation

/// Declared signature metadata. This is not an integrity or notarization result.
public struct ApplicationSignature: Codable, Sendable, Equatable {
    public let state: String
    public let metadataChecked: Bool
    public let adHoc: Bool
    public let identifier: String?
    public let team: String?
    public let signer: String?
    public let codeHash: String?
    public let groups: [String]
    public let complete: Bool

    public init(state: String, adHoc: Bool = false, metadataChecked: Bool = false, identifier: String? = nil, team: String? = nil, signer: String? = nil, codeHash: String? = nil, groups: [String] = [], complete: Bool = true) {
        self.state = state; self.adHoc = adHoc; self.metadataChecked = metadataChecked; self.identifier = identifier; self.team = team
        self.signer = signer; self.codeHash = codeHash; self.groups = groups; self.complete = complete
    }
    private enum CodingKeys: String, CodingKey { case state, adHoc, metadataChecked, identifier, team, signer, codeHash, groups, complete }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        state = try c.decode(String.self, forKey: .state); adHoc = try c.decodeIfPresent(Bool.self, forKey: .adHoc) ?? false
        metadataChecked = try c.decodeIfPresent(Bool.self, forKey: .metadataChecked) ?? false
        identifier = try c.decodeIfPresent(String.self, forKey: .identifier); team = try c.decodeIfPresent(String.self, forKey: .team)
        signer = try c.decodeIfPresent(String.self, forKey: .signer); codeHash = try c.decodeIfPresent(String.self, forKey: .codeHash)
        groups = try decodeArray(String.self, from: c, forKey: .groups); complete = try c.decode(Bool.self, forKey: .complete)
        guard groups.count <= 64, groups.allSatisfy({ $0.utf8.count <= 255 }),
              [identifier, team, signer, codeHash].allSatisfy({ ($0?.utf8.count ?? 0) <= 4096 }) else {
            throw DecodingError.dataCorruptedError(forKey: .groups, in: c, debugDescription: "App signature metadata exceeds its bounds")
        }
    }
}
