import EbbCore
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct ReviewLifecycleTests {
    private func fixture(source: String = "ui", state: String = "review", items: [PlanItem]? = nil, execution: PlanResult? = nil,
                         issue: String? = nil, scanLocation: Plan.ScanLocation? = nil,
                         body: (EbbStore, PendingReview, String) async throws -> Void) async throws {
        let token = "review-" + UUID().uuidString
        let plan = Plan(id: "owned-review", created: "2026-11-14T03:00:00Z", expires: "2100-01-01T00:00:00.123456789Z", source: source, items: items ?? [PlanItem(path: "/scan/kept.txt", safety: "caution", action: FindingAction(kind: "trash"))], needsApproval: true, approved: state == "approved", scanLocation: scanLocation)
        let review = PendingReview(plan: plan, state: state)
        await ReviewFixtureTransport.shared.register(token, reviews: [review], execution: execution, issue: issue)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: token, session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client)
        store.supportsReviewLifecycle = true
        do { try await body(store, review, token) }
        catch { await ReviewFixtureTransport.shared.unregister(token); throw error }
        await ReviewFixtureTransport.shared.unregister(token)
    }

    @Test func reviewLaterRemainsReachableAndDiscardKeepsSelections() async throws {
        try await fixture { store, review, token in
            store.selectedPaths = ["/scan/kept.txt"]
            store.selectedFindings = ["fixture-cache"]
            await store.refreshReviews()
            await store.openReview(review)
            #expect(store.reviewPlan?.id == review.id)
            #expect(!store.reviewOnly)
            store.reviewPlan = nil // Sheet dismissal retains the engine's review.
            await store.refreshReviews()
            #expect(store.reviews.map(\.id) == [review.id])
            await store.openReview(review)
            try await store.discardReview(review.plan)
            #expect(store.reviewPlan == nil)
            #expect(store.reviews.isEmpty)
            #expect(store.selectedPaths == ["/scan/kept.txt"])
            #expect(store.selectedFindings == ["fixture-cache"])
            #expect(await ReviewFixtureTransport.shared.writes(token) == ["discard"])
        }
    }

    @Test func approvedClientReviewStaysVisibleAndApprovalOnly() async throws {
        try await fixture(source: "mcp", state: "approved") { store, review, token in
            await store.refreshReviews()
            await store.openReview(review)
            #expect(store.reviewOnly)
            #expect(store.reviewPlan?.approved == true)
            #expect(ReviewDescription(review: review).status == "Approved · waiting for the client")
            #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
        }
    }

    @Test func savedAppReviewRetainsItsRecordedContextWithoutChangingSelection() async throws {
        let context = AppReviewContext(name: "Harbor", role: "data", relation: "container-metadata", identifier: "org.fixture.Harbor")
        let item = PlanItem(path: "/SampleDisk/Library/Containers/fixture", bytes: 128, safety: "caution", action: .init(kind: "trash"), appContext: context)
        try await fixture(source: "native-app-reset", items: [item]) { store, review, token in
            #expect(ReviewDescription(review: review).title == "Harbor · app data")
            store.selectedPaths = ["/unrelated/selection"]
            await store.refreshReviews()
            await store.openReview(review)
            #expect(store.reviewPlan?.items.first?.appContext == context)
            store.reviewPlan = nil
            await store.openReview(review)
            #expect(store.reviewPlan?.items == [item])
            #expect(store.selectedPaths == ["/unrelated/selection"])
            #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
        }
    }

    @Test func earlierAppReviewReopensForLocalConfirmation() async throws {
        try await fixture(source: "native-left-behind") { store, review, token in
            await store.refreshReviews()
            await store.openReview(review)
            #expect(store.reviewPlan?.id == review.id)
            #expect(!store.reviewOnly)
            #expect(ReviewDescription(review: review).source == "Prepared in ebb")
            #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
        }
    }

    @Test func appReviewRecoveryTargetsTheRecordedInstallationAmongSameNamedCopies() {
        let store = EbbStore()
        let exact = AppLibraryFixture.app(1, name: "Harbor Studio")
        let other = AppLibraryFixture.app(2, name: exact.name)
        store.appsState.replaceInventory([other, exact])
        store.appsState.selectedPath = other.path
        store.showApplicationFromReview(.init(name: exact.name, path: exact.path, applicationMissing: false, complete: true, outside: []))
        #expect(store.section == .apps)
        #expect(store.appsState.selectedPath == exact.path)
        store.showApplicationFromReview(.init(name: exact.name, path: "/Volumes/Unavailable/Harbor Studio.app", applicationMissing: false, complete: true, outside: []))
        #expect(store.appsState.selectedPath == nil)
    }

    @Test func appReviewRecoveryKeepsItsIdentityAcrossCatalogueChangesAndSearch() throws {
        let suite = "ebb.review-installation.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = InstalledAppsState(preferences: defaults)
        let store = EbbStore(appsState: state)
        let path = "/Applications/Harbor Studio.app"
        let original = ApplicationMetadata(name: "Harbor Studio", bundleId: "org.fixture.harbor", version: "1.0.0", path: path)
        let replacement = ApplicationMetadata(name: original.name, bundleId: "org.fixture.other", version: "1.0.0", path: path)
        let neighbor = ApplicationMetadata(name: original.name, bundleId: original.bundleId, path: "/Volumes/Archive" + path)
        func publish(_ apps: [ApplicationMetadata]) {
            store.acceptLiveAppCatalogue(ApplicationCatalogue(apps: apps, locations: ["/Applications"], complete: true))
        }
        publish([original, neighbor])
        store.showApplicationFromReview(.init(name: original.name, path: path, bundleId: original.bundleId, applicationMissing: false, complete: true))
        #expect(state.selectedPath == path)

        publish([replacement, neighbor])
        #expect(state.selectedPath == nil)
        #expect(state.unavailableReviewDestination?.path == path)
        state.filter = "No matching application"
        state.filter = "Harbor Studio"
        #expect(state.selectedPath == nil)
        #expect(state.listing.entries.count == 2)

        let updated = ApplicationMetadata(name: original.name, bundleId: original.bundleId, version: "2.0.0", path: path)
        publish([updated, neighbor])
        #expect(state.entry(at: state.selectedPath) == .live(updated))
        #expect(state.unavailableReviewDestination == nil)

        publish([replacement, neighbor])
        state.selectApp(replacement.path)
        #expect(state.reviewDestination == nil)
        #expect(state.entry(at: state.selectedPath) == .live(replacement))
    }

    @Test func runningOrUnknownReviewsNeverBecomeExecutable() async throws {
        for state in ["running", "future-state"] {
            try await fixture(state: state) { store, review, token in
                await store.openReview(review)
                #expect(store.reviewPlan == nil)
                #expect(store.reviewQueueError != nil)
                #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
            }
        }
    }

    @Test func legacyDiscardIsNeverAttempted() async throws {
        try await fixture { store, review, token in
            store.supportsReviewLifecycle = false
            do { try await store.discardReview(review.plan); Issue.record("legacy discard attempted") }
            catch PlanReviewError.unsupported { }
            #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
        }
    }

    @Test func reviewChangeDoesNotReloadTheFilePage() async throws {
        try await fixture { store, review, token in
            store.section = .apps
            store.pages.loadedSections.insert(.apps)
            try await store.receive(EbbEvent(name: "plans.changed", data: Data("{}".utf8)))
            #expect(store.reviews.map(\.id) == [review.id])
            #expect(store.pages.loadedSections.contains(.apps))
            #expect(await ReviewFixtureTransport.shared.reads(token) == ["reviews"])
        }
    }

    @Test func expiredReviewsCannotSendAnApprovalOrExecutionRequest() async throws {
        try await fixture { store, review, token in
            let expired = Plan(id: review.id, created: "", expires: "2000-01-01T00:00:00Z", source: "ui")
            for approveOnly in [false, true] {
                do {
                    _ = try await store.execute(expired, approveOnly: approveOnly)
                    Issue.record("Accepted an expired review")
                } catch PlanReviewError.unavailable { }
            }
            #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
            #expect(!store.cleaning)
        }
    }

    @Test func boundReviewRetainsItsLocationAndBlocksApprovalAfterEjectOrReplacement() async throws {
        let location = Plan.ScanLocation(path: "/scan", identity: "bound-original")
        try await fixture(scanLocation: location) { store, review, token in
            func status(identity: String) -> Status {
                Status(version: "0.8.334", scan: .init(running: false),
                       last: Meta(id: "scan", time: "", root: location.path, rootIdentity: identity),
                       defaultRoot: location.path, fullDiskAccess: true, access: .init(kind: "app"), askAvailable: false, sandboxed: true)
            }
            store.status = status(identity: location.identity)
            await store.openReview(review)
            let plan = try #require(store.reviewPlan)
            #expect(plan.scanLocation == location)
            #expect(store.reviewLocationIssue(for: plan, observedIssue: nil) == nil)
            let independent = Plan(id: "independent", created: "", expires: plan.expires, source: "native-apps")
            store.liveScan.savedLocationIssue = .unmounted(location.path)
            #expect(store.reviewLocationIssue(for: independent, observedIssue: store.currentSavedLocationIssue) == nil)
            do {
                _ = try await store.execute(plan, approveOnly: false)
                Issue.record("Submitted an approval for an ejected source")
            } catch PlanReviewError.location(let issue) { #expect(issue == .unmounted(location.path)) }

            store.liveScan.savedLocationIssue = nil
            store.status = status(identity: "replacement")
            do {
                _ = try await store.execute(plan, approveOnly: true)
                Issue.record("Submitted an approval for a replacement disk")
            } catch PlanReviewError.location(let issue) { #expect(issue == .changed(location.path)) }
            #expect(await ReviewFixtureTransport.shared.writes(token).isEmpty)
            store.reviewLocationOwner = store.client
            store.finishReviewDismissal()
            #expect(store.showStoragePicker && store.reviewLocationOwner == nil)
        }
    }

    @Test func verificationBetweenApprovalAndExecutionKeepsTheBoundReviewUnexecuted() async throws {
        let location = Plan.ScanLocation(path: "/scan", identity: "bound-original")
        try await fixture(scanLocation: location) { store, review, token in
            let plan = review.plan
            let saved = Meta(id: "scan", time: "", root: location.path, rootIdentity: location.identity)
            store.status = Status(version: "0.8.570", scan: .init(running: false), last: saved,
                defaultRoot: saved.root, fullDiskAccess: true, access: .init(kind: "app"), askAvailable: false, sandboxed: true)
            store.engineCapabilities.insert("bound-scan-root-v1")
            store.reviewPlan = plan
            store.selectedPaths = ["/scan/kept.txt"]
            let transport = ReviewFixtureTransport.shared
            await transport.respondWith(token, method: "POST", path: "/storage/selection",
                data: Data(#"{"path":"/scan","identity":"bound-original"}"#.utf8))
            let approval = await transport.hold(token, endpoint: "approve")
            let execution = Task { try await store.execute(plan, approveOnly: false) }
            await approval.waitUntilHeld()
            let verifying = await transport.hold(token, endpoint: "selection")
            store.revalidateSavedLocationOnActivation()
            let check = try #require(store.savedLocationCheck)
            await verifying.waitUntilHeld()
            await approval.release()
            do {
                _ = try await execution.value
                Issue.record("Executed a bound review during location verification")
            } catch PlanReviewError.location(let issue) { #expect(issue == .checking(saved.root)) }
            #expect(await transport.writes(token) == ["approve"])
            #expect(store.reviewPlan == plan && store.selectedPaths == ["/scan/kept.txt"])
            #expect(store.status?.last == saved && store.currentSavedLocationIssue == nil)
            let unrelated = Plan(id: "unrelated", created: "", expires: plan.expires, source: "native-apps")
            #expect(store.reviewLocationIssue(for: unrelated, observedIssue: nil) == nil)
            await verifying.release()
            await check.value
            #expect(store.reviewLocationIssue(for: plan, observedIssue: nil) == nil)
            #expect(!store.liveScan.checkingSavedLocation)
        }
    }

    @Test func partialExecutionKeepsPendingSelectionsAndRemovesTheConsumedReview() async throws {
        let items = ["/scan/caf\u{e9}.dmg", "/scan/cafe\u{301}.dmg"].map { PlanItem(path: $0, safety: "caution", action: FindingAction(kind: "trash"), findingId: "both-files") }
        let result = PlanResult(planId: "owned-review", freed: 64, done: 1, unprocessed: 1, ops: [EbbCore.Operation(id: "owned-review-0", planId: "owned-review", path: items[0].path, action: "trash", time: "", bytes: 64, result: "done", trashUrl: "/scan/.Trash/caf\u{e9}.dmg", logError: "disk full")])
        try await fixture(items: items, execution: result, issue: "history could not be saved") { store, review, token in
            store.selectedPaths = FilePathSet(items.map(\.path) + ["/scan/unrelated"])
            store.selectedFindings = ["both-files", "unrelated"]
            await store.refreshReviews()
            let outcome = try await store.execute(review.plan, approveOnly: false)
            #expect(outcome?.result == result)
            #expect(outcome?.attentionMessage == "history could not be saved")
            #expect(store.selectedPaths == [items[1].path, "/scan/unrelated"])
            #expect(!store.selectedPaths.contains(items[0].path))
            #expect(store.selectedFindings == ["both-files", "unrelated"])
            #expect(store.reviews.isEmpty)
            #expect(!store.cleaning)
            #expect(store.error == nil)
            #expect(await ReviewFixtureTransport.shared.writes(token) == ["approve", "execute"])
        }
    }
}
