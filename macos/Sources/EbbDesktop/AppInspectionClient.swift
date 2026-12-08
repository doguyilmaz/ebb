import EbbCore

protocol AppInspectionClient: AnyObject, Sendable {
    func startApplicationInspection(_ request: ApplicationInspectionRequest) async throws -> ApplicationInspection
    func waitForApplicationInspection(id: String) async throws -> ApplicationInspection
    func cancelApplicationInspection(id: String) async throws -> ApplicationInspection
}
