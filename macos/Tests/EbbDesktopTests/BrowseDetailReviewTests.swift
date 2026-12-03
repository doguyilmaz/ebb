import EbbCore
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseDetailReviewTests: XCTestCase {
    private let file = "/Studio Review/Archive/Review Copy.mov"
    private let other = "/Studio Review/Archive/Other.zip"

    func testDetailPresentationTracksFilesystemSpelling() {
        let state = ExploreState()
        let target = PathDetailTarget(path: "/scan/café")
        state.detailTarget = target
        let first = state.detailPresentationID
        state.detailTarget = target
        XCTAssertEqual(state.detailPresentationID, first)
        state.detailTarget = PathDetailTarget(path: target.path.decomposedStringWithCanonicalMapping)
        XCTAssertNotEqual(state.detailPresentationID, first)
    }

    func testTheDetailHandsOffTheExactDraftWithoutExecutingIt() async throws {
        try await fixture { store, token in
            let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            XCTAssertNil(store.reviewPlan)
            let before = await ReviewFixtureTransport.shared.requests(token)
            XCTAssertTrue(before.isEmpty)

            await draft.open(in: store)

            let requests = await ReviewFixtureTransport.shared.requests(token)
            let request = try XCTUnwrap(requests.first)
            XCTAssertEqual(requests.count, 1)
            XCTAssertEqual(request.method, "POST")
            XCTAssertEqual(request.path, "/api/v1/plans")
            XCTAssertEqual(try JSONDecoder().decode(PlanRequest.self, from: request.body),
                           PlanRequest(findingIds: ["cache"], findingScanId: "original", paths: [other, file],
                                       pathScanId: "original", source: "ui"))
            XCTAssertEqual(store.reviewPlan?.id, "detail-review")
            XCTAssertEqual(store.selectedPaths, [file, other])
            XCTAssertEqual(store.selectedFindings, ["cache"])
        }
    }

    func testDeferredDetailReviewResumesFromBrowseUntilTheCheckedDraftChanges() async throws {
        try await fixture { store, token in
            store.section = .explore
            store.exploreState.detailTarget = PathDetailTarget(path: file, layout: .file)
            store.supportsReviewLifecycle = true
            let detail = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            await detail.open(in: store)
            let plan = try XCTUnwrap(store.reviewPlan)
            store.reviewPlan = nil
            store.exploreState.detailTarget = nil
            let transport = ReviewFixtureTransport.shared
            await transport.respondWith(token, path: "/reviews/detail-review",
                                        data: try JSONEncoder().encode(PendingReview(plan: plan)))
            let footer = try XCTUnwrap(WorkspaceSelectionReview(store: store, section: .explore))
            await footer.open(in: store)
            XCTAssertEqual(store.reviewPlan, plan)
            XCTAssertEqual(store.reviews.count, 1)
            store.reviewPlan = nil
            store.togglePath(other)
            store.togglePath(other)
            XCTAssertNil(store.resumableSelectionReview)
            let changed = try XCTUnwrap(WorkspaceSelectionReview(store: store, section: .explore))
            await changed.open(in: store)
            let requests = await transport.requests(token)
            XCTAssertEqual(requests.map { $0.method + " " + $0.path },
                           ["POST /api/v1/plans", "GET /api/v1/reviews/detail-review", "POST /api/v1/plans"])
        }
    }

    func testResumeCanRetryAReadFailureWithoutMakingAnotherPlan() async throws {
        try await fixture { store, token in
            store.supportsReviewLifecycle = true
            let detail = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            await detail.open(in: store)
            let review = PendingReview(plan: try XCTUnwrap(store.reviewPlan))
            let transport = ReviewFixtureTransport.shared
            store.reviewPlan = nil
            await transport.respondWith(token, path: "/reviews",
                                        data: try JSONEncoder().encode(ReviewsResponse(reviews: [review])))
            await transport.respondWith(token, path: "/reviews/detail-review", status: 503,
                                        data: Data(#"{"error":"Try again later"}"#.utf8))
            await detail.open(in: store)
            XCTAssertNil(store.reviewPlan)
            XCTAssertEqual(store.resumableSelectionReview, review)
            await transport.respondWith(token, path: "/reviews/detail-review", data: try JSONEncoder().encode(review))
            await detail.open(in: store)
            XCTAssertEqual(store.reviewPlan, review.plan)
            store.reviewPlan = nil
            store.resultsRevision += 1
            XCTAssertNil(store.resumableSelectionReview)
            let writes = await transport.writes(token)
            XCTAssertEqual(writes, ["plans"])
        }
    }

    func testAnOlderEmptyQueueReadCannotRetireANewlyPreparedDraft() async throws {
        try await fixture { store, token in
            store.supportsReviewLifecycle = true
            let transport = ReviewFixtureTransport.shared
            let gate = await transport.hold(token, endpoint: "reviews")
            let fetching = Task { await store.refreshReviews() }
            await gate.waitUntilHeld()
            let detail = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            await detail.open(in: store)
            store.reviewPlan = nil
            await gate.release()
            await fetching.value
            XCTAssertEqual(store.reviews.map(\.id), ["detail-review"])
            XCTAssertEqual(store.resumableSelectionReview?.id, "detail-review")
            await store.refreshReviews()
            XCTAssertNil(store.resumableSelectionReview)
            XCTAssertTrue(store.reviews.isEmpty)
        }
    }

    func testLateResumeNeverOpensAfterSelectionChanges() async throws {
        try await fixture { store, token in
            store.supportsReviewLifecycle = true
            let detail = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            await detail.open(in: store)
            let plan = try XCTUnwrap(store.reviewPlan)
            store.reviewPlan = nil
            let transport = ReviewFixtureTransport.shared
            await transport.respondWith(token, path: "/reviews/detail-review",
                                        data: try JSONEncoder().encode(PendingReview(plan: plan)))
            let gate = await transport.hold(token, endpoint: "detail-review")
            let opening = Task { await detail.open(in: store) }
            await gate.waitUntilHeld()
            store.togglePath(other)
            await gate.release()
            await opening.value
            XCTAssertNil(store.reviewPlan)
            XCTAssertNil(store.error)
            let writes = await transport.writes(token)
            XCTAssertEqual(writes, ["plans"])
        }
    }

    func testResumeRejectsAChangedPlanAndKeepsTheCheckedDraft() async throws {
        try await fixture { store, token in
            store.supportsReviewLifecycle = true
            let detail = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            await detail.open(in: store)
            store.reviewPlan = nil
            let changed = Plan(id: "detail-review", created: "", expires: "2100-01-01T00:00:00Z",
                               source: "ui", bytes: 1000, needsApproval: true)
            let transport = ReviewFixtureTransport.shared
            await transport.respondWith(token, path: "/reviews/detail-review",
                                        data: try JSONEncoder().encode(PendingReview(plan: changed)))
            await detail.open(in: store)
            XCTAssertNil(store.reviewPlan)
            XCTAssertNil(store.resumableSelectionReview)
            XCTAssertEqual(store.error, PlanReviewError.unavailable.localizedDescription)
            XCTAssertEqual(store.selectedPaths, [file, other])
            let writes = await transport.writes(token)
            XCTAssertEqual(writes, ["plans"])
        }
    }

    func testMixedDraftWaitsForCurrentCleanupSuggestions() async throws {
        try await fixture { store, token in
            let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            store.findingsState.read.error = "Suggestions could not be refreshed"
            XCTAssertNil(WorkspaceSelectionReview(store: store, detailPath: file))
            await draft.open(in: store)
            let writes = await ReviewFixtureTransport.shared.writes(token)
            XCTAssertTrue(writes.isEmpty)
            XCTAssertNil(store.reviewPlan)
            XCTAssertEqual(store.selectedPaths, [file, other])
            XCTAssertEqual(store.selectedFindings, ["cache"])
        }
    }

    func testAnUnselectedDetailCanReviewTheExistingDraftWithoutAddingItsFile() async throws {
        try await fixture { store, token in
            store.selectedPaths = [other]
            let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            await draft.open(in: store)
            let requests = await ReviewFixtureTransport.shared.requests(token)
            XCTAssertEqual(requests.map(\.path), ["/api/v1/plans"])
            let request = try XCTUnwrap(requests.first)
            let selection = try JSONDecoder().decode(PlanRequest.self, from: request.body)
            XCTAssertEqual(selection.paths, [other])
            XCTAssertEqual(selection.findingIds, ["cache"])
            XCTAssertEqual(store.exploreState.detailTarget?.path, file)
            XCTAssertEqual(store.selectedPaths, [other])
            XCTAssertEqual(store.reviewPlan?.id, "detail-review")
        }
    }

    func testAChangedDraftScanOrConnectionDoesNotOpenTheDetailReview() async throws {
        try await fixture { store, token in
            let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            store.selectedFindings = ["different-cache"]
            await draft.open(in: store)
            store.selectedFindings = ["cache"]
            store.status = status(scanID: "replacement")
            await draft.open(in: store)
            store.status = status(scanID: "original")
            store.connection = .ready(try client(token: token))
            await draft.open(in: store)

            let requests = await ReviewFixtureTransport.shared.requests(token)
            XCTAssertTrue(requests.isEmpty)
            XCTAssertNil(store.reviewPlan)
            XCTAssertEqual(store.selectedPaths, [file, other])
        }
    }

    func testChangingTheCheckedFilesWhilePreparingDiscardsTheRetiredReview() async throws {
        try await fixture { store, token in
            let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            let transport = ReviewFixtureTransport.shared
            let gate = await transport.hold(token, endpoint: "plans")
            let preparing = Task { await draft.open(in: store) }
            await gate.waitUntilHeld()
            store.togglePath(other)
            await gate.release()
            await preparing.value

            XCTAssertNil(store.reviewPlan)
            XCTAssertTrue(store.reviews.isEmpty)
            XCTAssertEqual(store.exploreState.detailTarget?.path, file)
            XCTAssertEqual(store.selectedPaths, [file])
            let writes = await transport.writes(token)
            XCTAssertEqual(writes, ["plans", "discard"])
        }
    }

    func testDetailReviewRetiresWhenUserUnchecksAndRechecksTheSameFile() async throws {
        try await fixture { store, token in
            let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            let transport = ReviewFixtureTransport.shared
            let gate = await transport.hold(token, endpoint: "plans")
            let preparing = Task { await draft.open(in: store) }
            await gate.waitUntilHeld()
            store.togglePath(other)
            store.togglePath(other)
            await gate.release()
            await preparing.value

            XCTAssertNil(store.reviewPlan)
            XCTAssertTrue(store.reviews.isEmpty)
            XCTAssertEqual(store.selectedPaths, [file, other])
            let writes = await transport.writes(token)
            XCTAssertEqual(writes, ["plans", "discard"])
        }
    }

    func testFileReviewRetiresWhenProtectionChangesWithoutChangingTheScanOrSelection() async throws {
        for fromDetail in [true, false] {
            try await fixture { store, token in
                store.selectedFindings = []
                @MainActor func currentDraft() throws -> WorkspaceSelectionReview {
                    try XCTUnwrap(fromDetail ? WorkspaceSelectionReview(store: store, detailPath: file)
                                             : WorkspaceSelectionReview(store: store, section: store.section))
                }
                let draft = try currentDraft()
                let transport = ReviewFixtureTransport.shared
                let gate = await transport.hold(token, endpoint: "plans")
                let preparing = Task { await draft.open(in: store) }
                await gate.waitUntilHeld()
                store.invalidateResults()
                await gate.release()
                await preparing.value

                XCTAssertNil(store.reviewPlan)
                XCTAssertTrue(store.reviews.isEmpty)
                XCTAssertEqual(store.selectedPaths, [file, other])
                XCTAssertTrue(store.error?.contains("Check your selection") == true)
                store.error = nil
                let fresh = Plan(id: "fresh-review", created: "", expires: "2100-01-01T00:00:00Z",
                                 source: "ui", needsApproval: true)
                await transport.respondWith(token, method: "POST", path: "/plans", data: try JSONEncoder().encode(fresh))
                try await currentDraft().open(in: store)
                XCTAssertEqual(store.reviewPlan, fresh)
                XCTAssertEqual(store.reviews.map(\.id), [fresh.id])
                let writes = await transport.writes(token)
                XCTAssertEqual(writes, ["plans", "discard", "plans"])
            }
        }
    }

    func testReturningToTheSameFileDoesNotReopenAnEarlierPendingReview() async throws {
        try await fixture { store, token in
            let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            let transport = ReviewFixtureTransport.shared
            let gate = await transport.hold(token, endpoint: "plans")
            let preparing = Task { await draft.open(in: store) }
            await gate.waitUntilHeld()
            let target = store.exploreState.detailTarget
            store.exploreState.detailTarget = nil
            store.exploreState.detailTarget = target
            await gate.release()
            await preparing.value

            XCTAssertNil(store.reviewPlan)
            XCTAssertTrue(store.reviews.isEmpty)
            XCTAssertEqual(store.exploreState.detailTarget, target)
            XCTAssertEqual(store.selectedPaths, [file, other])
            let writes = await transport.writes(token)
            XCTAssertEqual(writes, ["plans", "discard"])
        }
    }

    func testReviewRefreshesBrowseWhenTheEngineHasANewerScan() async throws {
        try await fixture { store, token in
            let transport = ReviewFixtureTransport.shared
            store.section = .explore
            let newer = status(scanID: "replacement")
            await transport.respondWith(token, path: "/status", data: try JSONEncoder().encode(newer))
            await transport.respondWith(token, method: "POST", path: "/plans", status: 409,
                                        data: Data(#"{"code":"path-scan-changed","error":"Select your files again in Browse."}"#.utf8))

            await store.plan(store.cleanupSelection)

            let requests = await transport.requests(token)
            let post = try XCTUnwrap(requests.first)
            let sent = try JSONDecoder().decode(PlanRequest.self, from: post.body)
            XCTAssertEqual(sent.pathScanId, "original")
            XCTAssertEqual(sent.paths, [other, file])
            XCTAssertEqual(store.status?.last?.id, "replacement")
            XCTAssertTrue(store.selectedPaths.isEmpty)
            XCTAssertNil(store.reviewPlan)
            XCTAssertNil(store.busyAction)
            XCTAssertEqual(store.error, "Select your files again in Browse.")
        }
    }

    func testReviewRetiresALatePlanWhenBrowseAlreadyShowsTheNewScan() async throws {
        try await fixture { store, token in
            let transport = ReviewFixtureTransport.shared
            let gate = await transport.hold(token, endpoint: "plans")
            let request = store.cleanupSelection
            let preparing = Task { await store.plan(request) }
            await gate.waitUntilHeld()
            store.accept(status(scanID: "replacement"))
            await gate.release()
            await preparing.value

            XCTAssertNil(store.reviewPlan)
            XCTAssertTrue(store.reviews.isEmpty)
            XCTAssertTrue(store.selectedPaths.isEmpty)
            let writes = await transport.writes(token)
            XCTAssertEqual(writes, ["plans", "discard"])
        }
    }

    func testReviewRetiresALateFindingOnlyPlanWhenCleanupShowsTheNewScan() async throws {
        try await fixture { store, token in
            let transport = ReviewFixtureTransport.shared
            store.section = .findings
            let gate = await transport.hold(token, endpoint: "plans")
            let request = PlanRequest(findingIds: ["cache"], findingScanId: "original", source: "ui")
            let preparing = Task { await store.plan(request) }
            await gate.waitUntilHeld()
            store.accept(status(scanID: "replacement"))
            await gate.release()
            await preparing.value

            XCTAssertNil(store.reviewPlan)
            XCTAssertTrue(store.reviews.isEmpty)
            XCTAssertTrue(store.selectedFindings.isEmpty)
            XCTAssertTrue(store.error?.contains("Clean up") == true)
            let writes = await transport.writes(token)
            XCTAssertEqual(writes, ["plans", "discard"])
        }
    }

    func testDisconnectSendsAnExistingDraftToTheLocationPicker() async throws {
        try await fixture { store, token in
            let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, detailPath: file))
            store.liveScan.savedLocationIssue = .unmounted(try XCTUnwrap(store.status?.last?.root))
            XCTAssertNil(WorkspaceSelectionReview(store: store, detailPath: file))
            await draft.open(in: store)

            XCTAssertTrue(store.showStoragePicker)
            let requests = await ReviewFixtureTransport.shared.requests(token)
            XCTAssertTrue(requests.isEmpty)
            XCTAssertNil(store.reviewPlan)
            XCTAssertEqual(store.selectedPaths, [file, other])
            store.togglePath(file)
            store.togglePath(file)
            XCTAssertEqual(store.selectedPaths, [other])
        }
    }

    func testDisconnectRetiresAPreparedReviewForTheSavedScan() async throws {
        try await fixture { store, token in
            let transport = ReviewFixtureTransport.shared
            let gate = await transport.hold(token, endpoint: "plans")
            let request = store.cleanupSelection
            let issue = SavedLocationIssue.unmounted(try XCTUnwrap(store.status?.last?.root))
            let preparing = Task { await store.plan(request) }
            await gate.waitUntilHeld()
            store.liveScan.savedLocationIssue = issue
            await gate.release()
            await preparing.value

            XCTAssertNil(store.reviewPlan)
            XCTAssertTrue(store.reviews.isEmpty)
            XCTAssertEqual(store.selectedPaths, [file, other])
            let writes = await transport.writes(token)
            XCTAssertEqual(writes, ["plans", "discard"])
        }
    }

    func testWorkspaceReviewRetiresWhenSelectionIsClearedAndRecreated() async throws {
        let restoredSelection: Set<String> = [file, other]
        for section in [SidebarSection.overview, .explore, .findings] {
            try await fixture { store, token in
                store.section = section
                let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, section: section))
                let transport = ReviewFixtureTransport.shared
                let gate = await transport.hold(token, endpoint: "plans")
                let preparing = Task { await draft.open(in: store) }
                await gate.waitUntilHeld()
                store.selectedPaths = []
                store.selectedPaths = restoredSelection
                await gate.release()
                await preparing.value

                XCTAssertNil(store.reviewPlan, "\(section)")
                XCTAssertTrue(store.reviews.isEmpty)
                XCTAssertEqual(store.selectedPaths, restoredSelection)
                XCTAssertEqual(store.selectedFindings, ["cache"])
                let writes = await transport.writes(token)
                XCTAssertEqual(writes, ["plans", "discard"])
            }
        }
    }

    func testWorkspaceReviewRetiresTheOriginalVisitEvenWhenDiscardFails() async throws {
        try await fixture { store, token in
            store.supportsReviewLifecycle = true
            let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, section: .overview))
            let transport = ReviewFixtureTransport.shared
            let gate = await transport.hold(token, endpoint: "plans")
            await transport.respondWith(token, method: "POST", path: "/plans/detail-review/discard", status: 503,
                                        data: Data(#"{"error":"Try again later"}"#.utf8))
            let preparing = Task { await draft.open(in: store) }
            await gate.waitUntilHeld()
            store.section = .explore
            store.section = .overview
            await gate.release()
            await preparing.value

            let plan = Plan(id: "detail-review", created: "", expires: "2100-01-01T00:00:00Z", source: "ui")
            await transport.respondWith(token, path: "/reviews", data: try JSONEncoder().encode(ReviewsResponse(reviews: [.init(plan: plan)])))
            await store.refreshReviews()
            await store.openReview(.init(plan: plan))
            XCTAssertNil(store.reviewPlan)
            XCTAssertTrue(store.reviews.isEmpty)
            XCTAssertNil(store.error)
            let writes = await transport.writes(token)
            XCTAssertEqual(writes, ["plans", "discard"])
        }
    }

    func testWorkspaceReviewRetiresWhenItsSuggestionsAreReadAgain() async throws {
        try await fixture { store, token in
            let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, section: .overview))
            let transport = ReviewFixtureTransport.shared
            let gate = await transport.hold(token, endpoint: "plans")
            let preparing = Task { await draft.open(in: store) }
            await gate.waitUntilHeld()
            store.findingsState.read = .init(revision: store.resultsRevision, scanID: "original")
            await gate.release()
            await preparing.value

            XCTAssertNil(store.reviewPlan)
            XCTAssertTrue(store.reviews.isEmpty)
            XCTAssertEqual(store.selectedFindings, ["cache"])
            let writes = await transport.writes(token)
            XCTAssertEqual(writes, ["plans", "discard"])
        }
    }

    func testWorkspaceReviewSpansTheCheckedSelectionAcrossFilters() async throws {
        try await fixture { store, token in
            store.section = .findings
            let draft = try XCTUnwrap(WorkspaceSelectionReview(store: store, section: .findings))
            let transport = ReviewFixtureTransport.shared
            let gate = await transport.hold(token, endpoint: "plans")
            let preparing = Task { await draft.open(in: store) }
            await gate.waitUntilHeld()
            store.findingsState.filter = "outside the current filter"
            await gate.release()
            await preparing.value

            XCTAssertEqual(store.reviewPlan?.id, "detail-review")
            XCTAssertEqual(store.selectedFindings, ["cache"])
            XCTAssertEqual(store.selectedPaths, [file, other])
            let requests = await transport.requests(token)
            XCTAssertEqual(requests.map(\.path), ["/api/v1/plans"])
            let request = try XCTUnwrap(requests.first)
            let sent = try JSONDecoder().decode(PlanRequest.self, from: request.body)
            XCTAssertEqual(sent, PlanRequest(findingIds: ["cache"], findingScanId: "original", paths: [other, file],
                                             pathScanId: "original", source: "ui"))
        }
    }

    func testReviewDoesNotSendAnUncheckedDraftToAnOlderEngine() async throws {
        try await fixture { store, token in
            store.engineCapabilities.removeAll()
            await store.plan(store.cleanupSelection)

            let requests = await ReviewFixtureTransport.shared.requests(token)
            XCTAssertTrue(requests.isEmpty)
            XCTAssertEqual(store.selectedPaths, [file, other])
            XCTAssertNil(store.reviewPlan)
            XCTAssertTrue(store.error?.contains("updated ebb engine") == true)
        }
    }

    private func fixture(_ run: (EbbStore, String) async throws -> Void) async throws {
        let token = "browse-detail-" + UUID().uuidString
        let store = EbbStore()
        store.connection = .ready(try client(token: token))
        store.engineCapabilities = ["browse-review-scan-v1"]
        store.status = status(scanID: "original")
        store.findingsState.read = .init(revision: store.resultsRevision, scanID: "original")
        store.selectedPaths = [file, other]
        store.selectedFindings = ["cache"]
        store.exploreState.detailTarget = PathDetailTarget(path: file, layout: .file)
        let plan = Plan(id: "detail-review", created: "", expires: "2100-01-01T00:00:00Z",
                        source: "ui", needsApproval: true)
        let data = try JSONEncoder().encode(plan)
        await ReviewFixtureTransport.shared.register(token, reviews: [])
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/plans", data: data)
        do { try await run(store, token) }
        catch {
            await ReviewFixtureTransport.shared.unregister(token)
            throw error
        }
        await ReviewFixtureTransport.shared.unregister(token)
    }

    private func status(scanID: String) -> Status {
        let root = "/Studio Review"
        return Status(version: "1.0.0", scan: .init(running: false),
                      last: Meta(id: scanID, time: "2026-11-25T00:00:00Z", root: root, scanned: 100, files: 2),
                      defaultRoot: root, fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
    }

    private func client(token: String) throws -> EbbClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        return try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token,
                             session: URLSession(configuration: configuration))
    }
}
