import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct CleanupFilterTests {
    @Test func personalFilterKeepsCurrentLegacyAndManagedLabelsTogether() {
        let state = FindingsState()
        state.safety = "user-data"
        let visible = state.visible(CleanupWorkspaceFixture.findings(), category: nil)
        #expect(Set(visible.map(\.id)) == ["personal", "legacy-personal", "system"])
        #expect(visible.reduce(0) { $0 + $1.bytes } == 210)
    }

    @Test func categoryAndQueryApplyToTheSameShownItems() {
        let state = FindingsState()
        let all = CleanupWorkspaceFixture.findings()
        state.filter = "Archive"
        let shown = state.visible(all, category: "app-cache")
        #expect(shown.map(\.id) == ["cache-previews"])
        #expect(shown.reduce(0) { $0 + $1.bytes } == 671_088_640)
        state.safety = "user-data"
        #expect(state.visible(all, category: "app-cache").isEmpty)
    }

    @Test func directReviewContainsOnlyItsEligibleItemsAndNoOtherSelections() throws {
        let store = CleanupWorkspaceFixture.store()
        store.selectedPaths = ["/Users/sample/Documents/keep.txt"]
        store.selectedFindings = ["installers"]
        let selection = CleanupReviewSelection(CleanupWorkspaceFixture.findings().filter { $0.category == "app-cache" })
        #expect(selection.findingIDs == ["cache-downloads", "cache-previews"])
        let request = selection.request(scanID: "checked-scan")
        #expect(request.findingIds == selection.findingIDs)
        #expect(request.findingScanId == "checked-scan")
        #expect(request.paths.isEmpty)
        #expect(request.source == "ui")
        let reopened = PendingReview(plan: Plan(id: "cleanup", created: "2026-11-14T00:00:00Z", expires: "2100-01-01T00:00:00Z", source: try #require(request.source)))
        #expect(!reopened.approvalOnly, "A review created by the app must remain executable when reopened")
        #expect(store.selectedPaths == ["/Users/sample/Documents/keep.txt"])
        #expect(store.selectedFindings == ["installers"])
    }

    @Test func checkedViewUsesTheReviewableSetAcrossFiltersWithoutChangingEither() {
        let store = CleanupWorkspaceFixture.store(ignored: true)
        let state = store.findingsState
        state.filter = "Archive"
        state.safety = "regenerable"
        store.findingCategory = "app-cache"
        state.inspect("finding:cache-previews")
        state.inspectorPage = .locations
        store.selectedFindings = ["cache-previews", "installers", "cache-ignored", "system", "missing"]
        let filtered = state.visible(state.all, category: store.findingCategory)
        let initialScope = store.cleanupReviewScope

        state.showsSelection = true
        #expect(state.inspectedKey == nil)
        #expect(state.inspectorPage == .overview)
        let checked = state.selectedItems(state.all, ids: store.selectedFindings)
        #expect(Set(checked.map(\.id)) == ["cache-previews", "installers"])
        #expect(CleanupReviewSelection(checked).request().findingIds == ["cache-previews", "installers"])
        let checkedScope = store.cleanupReviewScope
        #expect(checkedScope != initialScope)
        state.inspect("finding:installers")
        state.inspectorPage = .details
        store.selectedFindings.remove("installers")
        #expect(store.cleanupReviewScope != checkedScope)

        state.showsSelection = false
        #expect(state.inspectedKey == "finding:cache-previews")
        #expect(state.inspectorPage == .locations)
        #expect(store.cleanupReviewScope == initialScope)
        #expect(state.visible(state.all, category: store.findingCategory) == filtered)
        #expect(store.selectedFindings == ["cache-previews", "cache-ignored", "system", "missing"])
    }

    @Test func findingsKeepTheirOwnScanIdentityUntilStatusAndReadAgree() throws {
        let store = CleanupWorkspaceFixture.store()
        store.connection = .ready(try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "cleanup-scan"))
        store.status = Status(version: "0.8.282", scan: ScanState(running: false), last: Meta(id: "current", time: "", root: "/scan"),
                              defaultRoot: "/scan", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        let findings = store.findings
        store.selectedFindings = ["installers"]
        store.acceptCleanupFindings(.init(findings: findings, scanId: "previous"), includesIgnored: false)
        #expect(!store.canReviewCleanupFindings)
        #expect(store.cleanupReviewScope.scanID == "previous")
        #expect(store.cleanupSelection.findingScanId == "previous")
        store.acceptCleanupFindings(.init(findings: findings, scanId: "current"), includesIgnored: false)
        #expect(store.canReviewCleanupFindings)
        #expect(store.cleanupSelection.findingScanId == "current")
        store.selectedFindings = []
        #expect(store.cleanupSelection.findingScanId == nil)

        store.acceptCleanupFindings(.init(findings: findings), includesIgnored: false)
        #expect(store.canReviewCleanupFindings)
        #expect(store.cleanupReviewScope.scanID == nil)
    }

    @Test func anOutdatedFindingReviewRefreshesTheListWithoutOpeningAPlan() async throws {
        let token = "cleanup-review-" + UUID().uuidString
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let store = CleanupWorkspaceFixture.store()
        store.section = .findings
        store.connection = .ready(try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: token, session: session))
        func status(_ id: String) -> Status {
            .init(version: "0.8.282", scan: .init(running: false), last: .init(id: id, time: "", root: "/scan"),
                  defaultRoot: "/scan", fullDiskAccess: true, access: .init(kind: "app"), askAvailable: false, sandboxed: true)
        }
        store.accept(status("old"))
        let visible = CleanupWorkspaceFixture.findings()
        store.acceptCleanupFindings(.init(findings: visible, scanId: "old"), includesIgnored: false)
        store.selectedFindings = ["installers"]
        let refreshed = visible.filter { $0.id == "installers" }
        await transport.respondWith(token, path: "/status", data: try JSONEncoder().encode(status("new")))
        await transport.respondWith(token, path: "/findings", data: try JSONEncoder().encode(FindingsResponse(findings: refreshed, scanId: "new")))
        await transport.respondWith(token, method: "POST", path: "/plans", status: 409,
                                    data: Data(#"{"code":"finding-scan-changed","error":"A newer scan changed these cleanup items."}"#.utf8))

        await store.plan(store.cleanupSelection)

        let requests = await transport.requests(token)
        let posts = requests.filter { $0.method == "POST" && $0.path == "/api/v1/plans" }
        #expect(posts.count == 1)
        let sent = try JSONDecoder().decode(PlanRequest.self, from: try #require(posts.first).body)
        #expect(sent.findingIds == ["installers"])
        #expect(sent.findingScanId == "old")
        #expect(store.reviewPlan == nil)
        #expect(store.busyAction == nil)
        #expect(store.status?.last?.id == "new")
        #expect(store.findings == refreshed)
        #expect(store.selectedFindings.isEmpty)
        #expect(store.canReviewCleanupFindings)
        #expect(store.error?.contains("newer scan") == true)
        await store.stop()
        await transport.unregister(token)
    }
}
