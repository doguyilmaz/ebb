import Foundation

extension EbbClient {
    public func startApplicationPresence(_ request: ApplicationPresenceRequest) async throws -> ApplicationPresenceSession {
        try validatePresenceID(request.id)
        return try await post("/apps/presence", body: request, timeout: 150)
    }

    public func applicationPresence(id: String) async throws -> ApplicationPresenceSession {
        try validatePresenceID(id)
        return try await get("/apps/presence/" + id)
    }

    public func refreshApplicationPresence(id: String) async throws -> ApplicationPresenceSession {
        try validatePresenceID(id)
        return try await post("/apps/presence/" + id + "/refresh", timeout: 150)
    }

    public func keepApplicationPresenceAlive(id: String) async throws -> ApplicationPresenceSession {
        try validatePresenceID(id)
        return try await post("/apps/presence/" + id + "/keepalive", timeout: 30)
    }

    public func dismissApplicationPresence(id: String, candidate: String) async throws -> ApplicationPresenceSession {
        try validatePresenceID(id); try validatePresenceID(candidate)
        return try await delete("/apps/presence/" + id + "/candidates/" + candidate, timeout: 30)
    }

    public func stopApplicationPresence(id: String) async throws {
        try validatePresenceID(id)
        let _: EmptyResponse = try await delete("/apps/presence/" + id, timeout: 30)
    }

    private func validatePresenceID(_ value: String) throws {
        guard value.count == 32, value.allSatisfy({ "0123456789abcdef".contains($0) }) else { throw EbbClientError.invalidEndpoint }
    }
}
