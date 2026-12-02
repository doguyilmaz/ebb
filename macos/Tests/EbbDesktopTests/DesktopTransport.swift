import Foundation
import EbbCore

actor DesktopTransport {
    static let shared = DesktopTransport()
    private var counts: [String: Int] = [:]
    private var held: CheckedContinuation<Void, Never>?
    private var started: CheckedContinuation<Void, Never>?
    private var isHeld = false
    private var holdsComparison = false
    private var comparisonFailure = false
    private var scanRequest: ScanRequest?
    private var planRequest: PlanRequest?
    private var planResponse: Plan?
    private var duplicateRequest: DuplicatesRequest?
    private var folderDuplicateRequest: FolderDuplicatesRequest?
    private var imageCatalogRequest: ImageCatalogRequest?
    private var retainsOldScan = false
    private var duplicatesRunning = false
    private var capabilities: [String]?
    private var holdsStatus = false
    private var stalePlan = false
    private var stalePlanCode = "duplicates-changed"
    private var executionRejection: (status: Int, code: String)?
    private var holdsPlan = false
    private var holdsPaletteSearch = false
    private var scanFailure: (status: Int, code: String)?
    private var heldDetailEndpoint: String?
    private var heldOverviewEndpoint: String?
    private var findingsResponse = FindingsResponse()
    private var findingsFailure = false
    private var ageFailure = false
    private var treeFailure = false
    private var treeResponsePath: String?
    private var failedFilesPath: String?
    private var filesResponsePath: String?
    private var emptyDirectoryPath: String?
    private var directoryItems: [String: [FileItem]] = [:]
    private var failedListingPath: String?
    private var listingFailureCode: String?
    private var listingResponsePath: String?

    func reset() { held?.resume(); held = nil; counts = [:]; isHeld = false; holdsComparison = false; comparisonFailure = false; scanRequest = nil; planRequest = nil; planResponse = nil; duplicateRequest = nil; folderDuplicateRequest = nil; imageCatalogRequest = nil; retainsOldScan = false; duplicatesRunning = false; capabilities = nil; holdsStatus = false; stalePlan = false; stalePlanCode = "duplicates-changed"; executionRejection = nil; holdsPlan = false; holdsPaletteSearch = false; scanFailure = nil; heldDetailEndpoint = nil; heldOverviewEndpoint = nil; findingsResponse = .init(); findingsFailure = false; ageFailure = false; treeFailure = false; treeResponsePath = nil; failedFilesPath = nil; filesResponsePath = nil; emptyDirectoryPath = nil; failedListingPath = nil; listingFailureCode = nil; listingResponsePath = nil; directoryItems = [:] }
    func holdDetail(_ endpoint: String) { heldDetailEndpoint = endpoint }
    func holdOverviewRead(_ endpoint: String) {
        if held == nil { isHeld = false }
        heldOverviewEndpoint = endpoint
    }
    func returnFindings(_ value: FindingsResponse) { findingsResponse = value }
    func failFindings(_ value: Bool) { findingsFailure = value }
    func failAges(_ value: Bool) { ageFailure = value }
    func failComparison(_ value: Bool) { comparisonFailure = value }
    func failTree(_ value: Bool) { treeFailure = value }
    func reportTree(at path: String?) { treeResponsePath = path }
    func failFiles(at path: String?) { failedFilesPath = path }
    func reportFiles(at path: String?) { filesResponsePath = path }
    func emptyDirectory(at path: String?) { emptyDirectoryPath = path }
    func listDirectory(_ path: String, items: [FileItem]) { directoryItems[path] = items }
    func failListing(at path: String?, code: String? = nil) { failedListingPath = path; listingFailureCode = code }
    func reportListing(at path: String?) { listingResponsePath = path }
    func rejectScan(status: Int = 409, code: String = "operation-busy") { scanFailure = (status, code) }
    func allowScan() { scanFailure = nil }
    func holdPaletteSearch() { holdsPaletteSearch = true }
    func holdStatus() { holdsStatus = true }
    func setCapabilities(_ value: [String]?) { capabilities = value }
    func runDuplicateSearch() { duplicatesRunning = true }
    func retainOldScan() { retainsOldScan = true }
    func lastScanRequest() -> ScanRequest? { scanRequest }
    func lastPlanRequest() -> PlanRequest? { planRequest }
    func setPlanResponse(_ plan: Plan?) { planResponse = plan }
    func lastDuplicateRequest() -> DuplicatesRequest? { duplicateRequest }
    func lastFolderDuplicateRequest() -> FolderDuplicatesRequest? { folderDuplicateRequest }
    func rejectStalePlan(code: String = "duplicates-changed") { stalePlan = true; stalePlanCode = code }
    func rejectExecution(status: Int, code: String) { executionRejection = (status, code) }
    func holdPlan() { holdsPlan = true }
    func statusCode(for request: URLRequest) -> Int {
        if request.httpMethod == "POST", request.url?.lastPathComponent == "execute", let executionRejection { return executionRejection.status }
        if request.url?.lastPathComponent == "diff", comparisonFailure { return 503 }
        if request.url?.lastPathComponent == "findings", findingsFailure { return 503 }
        if request.url?.lastPathComponent == "ages", ageFailure { return 503 }
        if request.url?.lastPathComponent == "tree", treeFailure { return 503 }
        if let url = request.url, url.lastPathComponent == "files", let failedFilesPath,
           URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "path" })?.value == failedFilesPath { return 503 }
        if let url = request.url, ["children", "directory"].contains(url.lastPathComponent), let failedListingPath,
           URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "path" })?.value == failedListingPath {
            return listingFailureCode == nil ? 503 : 409
        }
        if request.httpMethod == "POST", request.url?.lastPathComponent == "scans", let scanFailure { return scanFailure.status }
        return request.httpMethod == "POST" && request.url?.lastPathComponent == "plans" && stalePlan ? 409 : 200
    }
    func holdComparison() { holdsComparison = true }
    func count(_ endpoint: String) -> Int { counts[endpoint, default: 0] }
    func waitUntilHeld() async {
        if isHeld { return }
        await withCheckedContinuation { started = $0 }
    }
    func release() { held?.resume(); held = nil }

    func respond(_ request: URLRequest) async throws -> Data {
        let url = request.url!
        let endpoint = url.lastPathComponent
        let term = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value ?? ""
        counts[endpoint, default: 0] += 1
        let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "path" }?.value ?? "/scan"
        if ((["children", "files", "directory"].contains(endpoint) && path == "/scan/slow") || (endpoint == heldDetailEndpoint && path == "/scan/slow") || endpoint == heldOverviewEndpoint || (endpoint == "diff" && holdsComparison) || (endpoint == "status" && holdsStatus) || (endpoint == "plans" && holdsPlan) || (endpoint == "search" && term == "slow" && holdsPaletteSearch)) && !isHeld {
            isHeld = true
            started?.resume(); started = nil
            await withCheckedContinuation { held = $0 }
        }
        if ["children", "directory"].contains(endpoint), path == failedListingPath, let listingFailureCode {
            return try JSONSerialization.data(withJSONObject: ["code": listingFailureCode, "error": "The scan location changed."])
        }
        if url.path.hasPrefix("/api/v1/duplicates/images") {
            if request.httpMethod == "POST" { imageCatalogRequest = try JSONDecoder().decode(ImageCatalogRequest.self, from: body(of: request)) }
            guard let imageCatalogRequest else { throw URLError(.badServerResponse) }
            if request.httpMethod == "DELETE" { counts["image-cancel", default: 0] += 1 }
            let state = request.httpMethod == "DELETE" ? ImageCatalogState(id: endpoint, path: imageCatalogRequest.path, state: "cancelled", created: "", expires: "") : ImageSearchFixtureClient.ready(imageCatalogRequest)
            return try JSONEncoder().encode(state)
        }
        if url.path.hasPrefix("/api/v1/duplicates/folders") {
            if request.httpMethod == "POST" { folderDuplicateRequest = try JSONDecoder().decode(FolderDuplicatesRequest.self, from: body(of: request)) }
            guard let folderDuplicateRequest else { throw URLError(.badServerResponse) }
            let state = request.httpMethod == "DELETE" ? FolderDuplicatesState(id: endpoint, path: folderDuplicateRequest.path, state: "cancelled") : FolderDuplicateFixtureClient.ready(folderDuplicateRequest)
            return try JSONEncoder().encode(state)
        }
        var object: [String: Any]
        switch endpoint {
        case "duplicates":
            if request.httpMethod == "POST" { duplicateRequest = try JSONDecoder().decode(DuplicatesRequest.self, from: body(of: request)) }
            return try JSONEncoder().encode(DuplicatesState(running: request.httpMethod == "POST" || duplicatesRunning))
        case "current":
            if url.path.contains("/duplicates/") { return try JSONEncoder().encode(DuplicatesState(running: duplicatesRunning)) }
            return try JSONEncoder().encode(ScanState(running: false))
        case "scans":
            if let scanFailure { return try JSONSerialization.data(withJSONObject: ["code": scanFailure.code, "error": "Fixture scan refusal"]) }
            if let body = request.httpBody { scanRequest = try JSONDecoder().decode(ScanRequest.self, from: body) }
            else if let stream = request.httpBodyStream {
                stream.open(); defer { stream.close() }
                var data = Data(); var buffer = [UInt8](repeating: 0, count: 4096)
                while stream.hasBytesAvailable {
                    let count = stream.read(&buffer, maxLength: buffer.count)
                    guard count > 0 else { break }
                    data.append(buffer, count: count)
                }
                scanRequest = try JSONDecoder().decode(ScanRequest.self, from: data)
            }
            return try JSONEncoder().encode(ScanState(running: false))
        case "status":
            if retainsOldScan {
                return try JSONEncoder().encode(Status(version: "0.4.0", scan: ScanState(running: false), last: Meta(id: "old-scan", time: "2026-11-12T10:00:00Z", root: "/scan"), defaultRoot: "/scan", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true))
            }
            let full = scanRequest?.full ?? true
            return try JSONEncoder().encode(Status(version: "0.4.0", scan: ScanState(running: false), last: Meta(id: "new-scan", time: "2026-11-13T12:00:00Z", root: "/scan", files: 42, incremental: !full, changed: 0), defaultRoot: "/scan", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true))
        case "plans":
            if request.httpMethod == "POST" {
                planRequest = try JSONDecoder().decode(PlanRequest.self, from: body(of: request))
                if stalePlan { return try JSONSerialization.data(withJSONObject: ["code": stalePlanCode, "error": "The duplicate result is stale."]) }
                if let planResponse { return try JSONEncoder().encode(planResponse) }
                let paths = planRequest?.duplicates?.copyGroups?.flatMap(\.targetPaths) ?? []
                let items = paths.map {
                    PlanItem(path: $0, safety: "caution", action: .init(kind: "trash"))
                }
                return try JSONEncoder().encode(Plan(id: "review-plan", created: "2026-11-14T03:00:00Z", expires: "2026-11-14T03:10:00Z", source: "ui", items: items, needsApproval: true))
            }
            return try JSONEncoder().encode(PendingPlans())
        case "discard": return Data("{}".utf8)
        case "approve": return try JSONEncoder().encode(Plan(id: "review-plan", created: "", expires: "", source: "ui", approved: true))
        case "execute":
            if let executionRejection {
                return try JSONSerialization.data(withJSONObject: ["code": executionRejection.code, "error": "The reviewed folder search is no longer current."])
            }
            throw URLError(.badURL)
        case "apps": return try JSONEncoder().encode(AppsResponse())
        case "volume": return try JSONEncoder().encode(StorageBreakdown(capacity: 1000, used: 400, free: 600, scanned: 100))
        case "findings": return try JSONEncoder().encode(findingsResponse)
        case "presets": return Data("[]".utf8)
        case "explain": object = ["item": ["path": path, "name": URL(fileURLWithPath: path).lastPathComponent, "kind": path.hasSuffix(".bin") ? "file" : "dir", "alloc": 4096, "bytes": 4096, "files": 1, "modified": 1], "findings": [], "biggest": []]
        case "ages": object = ageFailure ? ["code": "age-fixture-failure", "error": "Fixture age read failed"] : ["path": path, "buckets": []]
        case "diff":
            let target = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "to" }?.value ?? "scan-1"
            return try JSONEncoder().encode(DiffResponse(to: Meta(id: target, time: "2026-11-12T10:00:00Z", root: "/scan")))
        case "health":
            var health: [String: Any] = ["ok": true, "version": "0.2.0", "allowed": true]
            if let capabilities { health["capabilities"] = capabilities }
            object = health
        case "children", "files":
            if let fixture = directoryItems[path] {
                return try JSONEncoder().encode(ChildrenResponse(path: path, items: fixture))
            }
            object = ["path": path, "items": [["path": path + "/item", "name": path, "kind": "file", "alloc": 100, "bytes": 100, "files": 1, "modified": 1]]]
        case "directory":
            let items: [[String: Any]]
            if let fixture = directoryItems[path] {
                let matches = term.isEmpty ? fixture : fixture.filter { $0.name.localizedCaseInsensitiveContains(term) }
                items = try JSONSerialization.jsonObject(with: JSONEncoder().encode(matches)) as? [[String: Any]] ?? []
            } else {
                items = path == emptyDirectoryPath ? [] :
                    [["path": path + "/small", "name": "small", "kind": "file", "alloc": 4096, "bytes": 4096, "files": 1, "modified": 1]]
            }
            object = ["path": path, "items": items, "total": directoryItems[path]?.count ?? items.count, "matched": items.count, "truncated": false, "unreadable": 0, "changed": 0]
        case "search":
            object = ["items": [["path": "/scan/" + term + ".bin", "name": term + ".bin", "kind": "file", "alloc": 100, "bytes": 100, "files": 1, "modified": 1]]]
            if term == "next-snapshot" { object["scanId"] = "later-scan" }
        case "tree": object = treeFailure ? ["code": "fixture-tree-failure", "error": "Fixture folder read failed"] : ["path": path, "root": ["id": 1, "name": path, "kind": 0, "alloc": 100, "unique": 100, "files": 1, "children": []]]
        case "history": object = ["snapshots": []]
        case "ops": object = ["ops": []]
        default: throw URLError(.badURL)
        }
        let reportedPath = endpoint == "tree" ? treeResponsePath : endpoint == "files" ? filesResponsePath :
            ["children", "directory"].contains(endpoint) ? listingResponsePath : nil
        if let reportedPath {
            return try JSONSerialization.data(withJSONObject: object.merging(["path": reportedPath]) { _, reported in reported })
        }
        return try JSONSerialization.data(withJSONObject: object)
    }

    private func body(of request: URLRequest) throws -> Data {
        if let data = request.httpBody { return data }
        guard let stream = request.httpBodyStream else { throw URLError(.badServerResponse) }
        stream.open(); defer { stream.close() }
        var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count < 0 { throw URLError(.badServerResponse) }
            if count == 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
