import EbbCore

protocol AppPresenceClient: AnyObject, Sendable {
    func startApplicationPresence(_ request: ApplicationPresenceRequest) async throws -> ApplicationPresenceSession
    func refreshApplicationPresence(id: String) async throws -> ApplicationPresenceSession
    func keepApplicationPresenceAlive(id: String) async throws -> ApplicationPresenceSession
    func dismissApplicationPresence(id: String, candidate: String) async throws -> ApplicationPresenceSession
    func stopApplicationPresence(id: String) async throws
}
