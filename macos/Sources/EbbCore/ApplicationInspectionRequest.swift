import Foundation

public struct ApplicationInspectionRequest: Codable, Sendable, Equatable {
    public let id: String
    public let target: ApplicationInspectionTarget
    public let expectedMetadataRevision: String?

    public var path: String? { if case .installed(let path, _) = target { path } else { nil } }
    public var paths: [String] { if case .installed(_, let paths) = target { paths } else { [] } }
    public var presence: ApplicationPresenceSelection? { if case .observed(let selection) = target { selection } else { nil } }

    public init(id: String = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased(), path: String, paths: [String] = [], expectedMetadataRevision: String? = nil) {
        self.id = id; target = .installed(path: path, additionalPaths: paths)
        self.expectedMetadataRevision = expectedMetadataRevision
    }

    public init(id: String = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased(), presence: ApplicationPresenceSelection) {
        self.id = id; target = .observed(presence)
        expectedMetadataRevision = nil
    }

    private enum CodingKeys: String, CodingKey { case id, path, paths, presence, expectedMetadataRevision }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        if let selection = try values.decodeIfPresent(ApplicationPresenceSelection.self, forKey: .presence) {
            guard !values.contains(.path), !values.contains(.paths), !values.contains(.expectedMetadataRevision) else {
                throw DecodingError.dataCorruptedError(forKey: .presence, in: values, debugDescription: "Choose an installed app or an observation, not both.")
            }
            target = .observed(selection)
            expectedMetadataRevision = nil
        } else {
            target = .installed(path: try values.decode(String.self, forKey: .path), additionalPaths: try values.decodeIfPresent([String].self, forKey: .paths) ?? [])
            expectedMetadataRevision = try ApplicationRevisionDecoder.decode(from: values, key: .expectedMetadataRevision)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        switch target {
        case .installed(let path, let paths):
            try values.encode(path, forKey: .path)
            try values.encode(paths, forKey: .paths)
            try values.encodeIfPresent(expectedMetadataRevision, forKey: .expectedMetadataRevision)
        case .observed(let selection):
            try values.encode(selection, forKey: .presence)
        }
    }
}
