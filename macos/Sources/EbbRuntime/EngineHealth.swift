import Foundation

struct EngineHealth: Decodable, Sendable {
    let ok: Bool
    let version: String
    let allowed: Bool
    let port: Int?
}
