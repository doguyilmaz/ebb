import Foundation

extension EbbClient {
    public func applicationCatalogue(paths: [String] = []) async throws -> ApplicationCatalogue {
        try await post("/apps/catalogue", body: ApplicationCatalogueRequest(paths: paths))
    }

    public func startApplicationInspection(_ request: ApplicationInspectionRequest) async throws -> ApplicationInspection {
        let ids = [request.id] + (request.presence.map { [$0.session, $0.candidate] } ?? [])
        guard ids.allSatisfy({ id in id.count == 32 && id.allSatisfy({ "0123456789abcdef".contains($0) }) }) else { throw EbbClientError.invalidEndpoint }
        return try await post("/apps/inspections", body: request, timeout: 30)
    }

    public func waitForApplicationInspection(id: String) async throws -> ApplicationInspection {
        guard id.count == 32, id.allSatisfy({ "0123456789abcdef".contains($0) }) else { throw EbbClientError.invalidEndpoint }
        return try await get("/apps/inspections/" + id + "?wait=1", timeout: 150)
    }

    public func cancelApplicationInspection(id: String) async throws -> ApplicationInspection {
        guard id.count == 32, id.allSatisfy({ "0123456789abcdef".contains($0) }) else { throw EbbClientError.invalidEndpoint }
        return try await delete("/apps/inspections/" + id, timeout: 150)
    }
}
