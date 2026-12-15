import Foundation

struct EngineServerRecord: Decodable, Equatable, Sendable {
    let pid: Int
    let port: Int
    let version: String
    let daemon: Bool
    var desktop: Bool?
    var instance: String?
}
