import AppKit
import EbbCore
import Foundation
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct CleanupAnnotationTests {
    @Test func inspectorSelectionUsesTheCurrentFindingAndPreservesTheRestOfTheDraft() async throws {
        try await fixture { store, newer, _, _ in
            let client = try #require(store.client)
            let (mixed, kept) = CleanupWorkspaceFixture.protectedFindings()
            let other = try #require(store.findings.first { $0.id == "installers" })
            let read = FindingsResponse(findings: [mixed, kept, other], scanId: store.status?.last?.id)
            store.acceptCleanupFindings(read, includesIgnored: false)
            let key = "finding:" + mixed.id
            store.findingsState.inspect(key)
            store.selectedFindings = [other.id]
            let scope = store.cleanupReviewScope

            store.setCleanupFinding(mixed.id, selected: true, inspection: key, scope: scope, client: client)
            #expect(store.selectedFindings == [mixed.id, other.id])
            #expect(CleanupReviewSelection([mixed]).findingIDs == [mixed.id])
            #expect(CleanupReviewSelection(store.findingsState.selectedItems(store.findings, ids: store.selectedFindings)).findingIDs == [other.id, mixed.id])

            store.findingsState.inspect("finding:" + kept.id)
            store.setCleanupFinding(mixed.id, selected: false, inspection: key, scope: scope, client: client)
            store.setCleanupFinding(kept.id, selected: true, inspection: "finding:" + kept.id, scope: scope, client: client)
            #expect(store.selectedFindings == [mixed.id, other.id])

            store.findingsState.inspect(key)
            store.acceptCleanupFindings(read, includesIgnored: false)
            store.setCleanupFinding(mixed.id, selected: false, inspection: key, scope: scope, client: client)
            let current = store.cleanupReviewScope
            store.setCleanupFinding(mixed.id, selected: false, inspection: key, scope: current, client: newer)
            store.liveScan.savedLocationIssue = .unmounted("/scan")
            store.setCleanupFinding(mixed.id, selected: false, inspection: key, scope: current, client: client)
            #expect(store.selectedFindings == [mixed.id, other.id])

            store.liveScan.savedLocationIssue = nil
            store.setCleanupFinding(mixed.id, selected: false, inspection: key, scope: current, client: client)
            #expect(store.selectedFindings == [other.id])
            #expect(store.findingsState.inspectedKey == key)
        }
    }

    @Test func protectionChangeRetiresOnlyTheFullyProtectedSelection() async throws {
        try await fixture { store, _, token, _ in
            let (mixed, protected) = CleanupWorkspaceFixture.protectedFindings()
            store.selectedFindings = [mixed.id, protected.id]
            let selectionScope = store.cleanupReviewScope
            let client = try #require(store.client)
            let response = FindingsResponse(findings: [mixed, protected])
            await ReviewFixtureTransport.shared.respondWith(token, path: "/findings", data: try JSONEncoder().encode(response))

            try await store.receive(EbbEvent(name: "protection.changed", data: Data()), from: client)

            #expect(store.findings == [mixed, protected])
            #expect(store.selectedFindings == [mixed.id])
            #expect(store.cleanupReviewScope != selectionScope)
            #expect(CleanupReviewSelection(store.findings).findingIDs == [mixed.id])
            #expect(mixed.reviewBytes == mixed.targets[1].bytes && protected.reviewBytes == 0)
        }
    }

    private func fixture(_ body: (EbbStore, EbbClient, String, String) async throws -> Void) async throws {
        let oldToken = "annotation-old-" + UUID().uuidString
        let newToken = "annotation-new-" + UUID().uuidString
        await ReviewFixtureTransport.shared.register(oldToken, reviews: [], findings: CleanupWorkspaceFixture.findings().filter { !$0.ignored && $0.id != "cache-previews" })
        await ReviewFixtureTransport.shared.register(newToken, reviews: [])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let oldSession = URLSession(configuration: configuration), newSession = URLSession(configuration: configuration)
        defer { oldSession.invalidateAndCancel(); newSession.invalidateAndCancel() }
        let old = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: oldToken, session: oldSession)
        let newer = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: newToken, session: newSession)
        let store = CleanupWorkspaceFixture.store()
        store.connection = .ready(old); store.section = .findings
        store.status = Status(version: "0.8.16", scan: ScanState(running: false), last: Meta(id: "scan", time: "2026-11-14T00:00:00Z", root: "/scan"), defaultRoot: "/scan", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        do { try await body(store, newer, oldToken, newToken) }
        catch { await ReviewFixtureTransport.shared.unregister(oldToken); await ReviewFixtureTransport.shared.unregister(newToken); throw error }
        await ReviewFixtureTransport.shared.unregister(oldToken); await ReviewFixtureTransport.shared.unregister(newToken)
    }

    @Test func oldIgnoreCompletionCannotClearNewConnectionSelectionOrReloadIt() async throws {
        try await fixture { store, newer, oldToken, newToken in
            let finding = try #require(store.findings.first)
            let gate = await ReviewFixtureTransport.shared.hold(oldToken, endpoint: "ignores")
            var saved: [Bool] = []
            let task = Task { await store.ignore(finding, onSaved: { saved.append($0) }) }
            await gate.waitUntilHeld()
            store.connection = .ready(newer)
            store.selectedFindings = [finding.id, "new-selection"]
            let revision = store.resultsRevision
            await gate.release()
            #expect(await task.value == false)
            #expect(saved.isEmpty)
            #expect(store.selectedFindings == [finding.id, "new-selection"])
            #expect(store.resultsRevision == revision)
            #expect(await ReviewFixtureTransport.shared.reads(newToken).isEmpty)
        }
    }

    @Test func anOldFailureDoesNotOverwriteTheNewConnectionMessage() async throws {
        try await fixture { store, newer, oldToken, _ in
            let finding = try #require(store.findings.first)
            await ReviewFixtureTransport.shared.failWrites(oldToken, message: "Old connection failed")
            let gate = await ReviewFixtureTransport.shared.hold(oldToken, endpoint: "ignores")
            let task = Task { await store.ignore(finding) }
            await gate.waitUntilHeld()
            store.connection = .ready(newer); store.error = "Current connection message"
            await gate.release()
            #expect(await task.value == false)
            #expect(store.error == "Current connection message")
        }
    }

    @Test func aSuccessfulIgnoreRemovesOnlyThatSelectionAndReloadsItsPage() async throws {
        try await fixture { store, _, oldToken, _ in
            let finding = try #require(store.findings.first)
            store.selectedFindings = [finding.id, "installers"]
            #expect(await store.ignore(finding))
            #expect(store.selectedFindings == ["installers"])
            #expect(await ReviewFixtureTransport.shared.writes(oldToken) == ["ignores"])
            #expect(await ReviewFixtureTransport.shared.reads(oldToken) == ["findings"])
        }
    }

    @Test func ignoreAcknowledgementArrivesBeforeTheDependentReadCompletes() async throws {
        try await fixture { store, _, token, _ in
            let finding = try #require(store.findings.first)
            let write = await ReviewFixtureTransport.shared.hold(token, endpoint: "ignores")
            var saved: [Bool] = []
            let edit = Task { await store.ignore(finding, onSaved: { saved.append($0) }) }
            await write.waitUntilHeld()
            #expect(saved.isEmpty)
            let read = await ReviewFixtureTransport.shared.hold(token, endpoint: "findings")
            await write.release()
            await read.waitUntilHeld()
            #expect(saved == [true])
            await read.release()
            #expect(await edit.value)
        }
    }

    @Test func currentDraftCannotBeEditedOrSubmittedDuringARequestedReread() async throws {
        try await fixture { store, _, token, _ in
            let transport = ReviewFixtureTransport.shared
            await store.load(force: true)
            let client = try #require(store.client)
            let reviewable = store.findings.first(where: \.canReview)
            let finding = try #require(reviewable)
            let key = "finding:" + finding.id
            store.findingsState.inspect(key)
            store.selectedFindings = [finding.id]
            let scope = store.cleanupReviewScope
            let gate = await transport.hold(token, endpoint: "findings")
            let refresh = Task { await store.load(force: true) }
            await gate.waitUntilHeld()

            #expect(store.loading && store.canReviewCleanupFindings)
            store.setCleanupFinding(finding.id, selected: false, inspection: key, scope: scope, client: client)
            await store.prepareCleanupReview(.init([finding]), scope: scope, inspectionKey: key, on: client)
            #expect(store.selectedFindings == [finding.id] && store.reviewPlan == nil)
            #expect(await transport.requests(token).allSatisfy { $0.method == "GET" && $0.path == "/api/v1/findings" })
            await gate.release()
            await refresh.value
            #expect(!store.loading && store.findingsState.inspectedKey == key)
            #expect(store.selectedFindings == [finding.id] && store.canReviewCleanupFindings)
        }
    }

    @Test(arguments: ["clear", "legacy-clear", "leave-and-return", "inspect-and-return", "reread", "discard-failure"])
    func aChangedCleanupDraftRetiresTheHeldReview(change: String) async throws {
        try await fixture { store, _, token, _ in
            let transport = ReviewFixtureTransport.shared
            let finding = try #require(store.findings.first)
            let client = try #require(store.client)
            let scanID = change == "legacy-clear" ? nil : store.status?.last?.id
            let findings = FindingsResponse(findings: store.findings, scanId: scanID)
            store.acceptCleanupFindings(findings, includesIgnored: false)
            store.selectedFindings = [finding.id]
            let key = "finding:" + finding.id
            store.findingsState.inspect(key)
            store.supportsReviewLifecycle = true
            let prepared = Plan(id: "held-cleanup", created: "", expires: "2099-01-01T00:00:00Z", source: "ui",
                items: [.init(path: "/scan/retained.tmp", safety: "regenerable", action: .init(kind: "delete"), findingId: finding.id)])
            await transport.respondWith(token, method: "POST", path: "/plans", data: try JSONEncoder().encode(prepared))
            if change == "discard-failure" {
                await transport.respondWith(token, method: "POST", path: "/plans/held-cleanup/discard", status: 503, data: Data())
            }
            let scope = store.cleanupReviewScope
            let checked = change == "inspect-and-return" ? nil : store.selectedFindings
            let inspection = change == "inspect-and-return" ? key : nil
            let gate = await transport.hold(token, endpoint: "plans")
            let request = Task {
                await store.prepareCleanupReview(.init([finding]), scope: scope, checkedIDs: checked, inspectionKey: inspection, on: client)
            }
            await gate.waitUntilHeld()
            switch change {
            case "leave-and-return": store.section = .overview; store.section = .findings
            case "inspect-and-return": store.findingsState.inspect(nil); store.findingsState.inspect(key)
            case "reread": store.acceptCleanupFindings(findings, includesIgnored: false)
            default: store.selectedFindings.removeAll()
            }
            // The helper can announce the pending review before its POST arrives.
            store.reviews = [.init(plan: prepared)]
            await gate.release()
            await request.value
            #expect(store.reviewPlan == nil && store.reviews.isEmpty && store.error == nil)
            #expect(store.busyAction == nil)
            let posts = await transport.requests(token).filter { $0.method == "POST" }
            #expect(posts.map(\.path) == ["/api/v1/plans", "/api/v1/plans/held-cleanup/discard"])
            let sent = try JSONDecoder().decode(PlanRequest.self, from: try #require(posts.first).body)
            #expect(sent.findingIds == [finding.id] && sent.findingScanId == scanID)
            if change == "discard-failure" {
                await transport.respondWith(token, path: "/reviews", data: try JSONEncoder().encode(ReviewsResponse(reviews: [.init(plan: prepared)])))
                await store.refreshReviews()
                #expect(store.reviews.isEmpty)
            }
        }
    }

    @Test func aCheckedCleanupReviewSurvivesAFilterChangeAndKeepsItsExactDraft() async throws {
        try await fixture { store, _, token, _ in
            let transport = ReviewFixtureTransport.shared
            let finding = try #require(store.findings.first)
            let client = try #require(store.client)
            store.acceptCleanupFindings(.init(findings: store.findings, scanId: store.status?.last?.id), includesIgnored: false)
            store.selectedFindings = [finding.id]
            let prepared = Plan(id: "filter-check", created: "", expires: "2099-01-01T00:00:00Z", source: "ui")
            await transport.respondWith(token, method: "POST", path: "/plans", data: try JSONEncoder().encode(prepared))
            let checked = store.selectedFindings
            let scope = store.cleanupReviewScope
            let gate = await transport.hold(token, endpoint: "plans")
            let request = Task { await store.prepareCleanupReview(.init([finding]), scope: scope, checkedIDs: checked, on: client) }
            await gate.waitUntilHeld()
            store.findingsState.filter = "No matching items"
            await gate.release()
            await request.value
            #expect(store.reviewPlan == prepared && store.selectedFindings == checked)
            #expect(await transport.writes(token) == ["plans"])
        }
    }

    @Test(arguments: [false, true]) func cancelledPreparationRetainsTheDraftAndItsList(dark: Bool) async throws {
        try await fixture { store, _, token, _ in
            let transport = ReviewFixtureTransport.shared
            let reviewable = store.findings.first(where: \.canReview)
            let finding = try #require(reviewable)
            let client = try #require(store.client)
            store.acceptCleanupFindings(.init(findings: store.findings, scanId: store.status?.last?.id), includesIgnored: false)
            store.selectedFindings = [finding.id]
            store.supportsReviewLifecycle = true
            let prepared = Plan(id: "cancelled-cleanup", created: "", expires: "2099-01-01T00:00:00Z", source: "ui")
            await transport.respondWith(token, method: "POST", path: "/plans", data: try JSONEncoder().encode(prepared))
            let scope = store.cleanupReviewScope
            let (host, window) = AppLibraryFixture.mount(FindingsView(store: store).environment(\.colorScheme, dark ? .dark : .light)
                .buttonStyle(EbbButtonStyle()).background(EbbTheme.paper), size: CGSize(width: 1000, height: 704),
                appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let outline = try #require(AppLibraryFixture.views(host).compactMap { $0 as? CleanupOutlineView }.first)
            let scroll = try #require(outline.enclosingScrollView)
            let frame = scroll.convert(scroll.bounds, to: host)
            let gate = await transport.hold(token, endpoint: "plans")
            let request = Task {
                await store.prepareCleanupReview(.init([finding]), scope: scope, checkedIDs: [finding.id], on: client)
            }
            await gate.waitUntilHeld()
            do {
                let progress = try #require(store.currentCleanupReviewPreparation)
                #expect(progress.itemCount == 1 && progress.itemTitle == finding.title)
                store.cancelCleanupReviewPreparation(UUID())
                #expect(store.currentCleanupReviewPreparation?.isCancelling == false)
                host.layoutSubtreeIfNeeded()
                let checking = ["Checking 1 cleanup item", "Cancel", "All files", "Select"]
                let ready = try RenderedViewText.frames(in: host, labels: checking)
                for label in checking { #expect(ready[label] != nil) }
                let categories = try #require(AppLibraryFixture.views(host).compactMap { $0 as? NSSegmentedControl }.first { $0.segmentCount == 4 })
                #expect(categories.convert(categories.bounds, to: host).minX >= 20)
                // Vision reports fractional glyph bounds rather than the control frame.
                if let select = ready["Select"] {
                    let edge = try RenderedHeadingPixels.trailingEdges(in: host, headings: [select], minimumContrast: 0.10)[0]
                    #expect(edge <= host.bounds.maxX - 23.5)
                }
                #expect(scroll.convert(scroll.bounds, to: host) == frame)
                try captureCleanupPreparation(host, dark: dark, state: "checking")

                store.cancelCleanupReviewPreparation(progress.draft.id)
                host.layoutSubtreeIfNeeded()
                #expect(store.currentCleanupReviewPreparation?.isCancelling == true && store.working)
                let cancelled = try RenderedViewText.frames(in: host, labels: ["Cancelling review"])
                #expect(cancelled["Cancelling review"] != nil)
                #expect(scroll.convert(scroll.bounds, to: host) == frame)
                try captureCleanupPreparation(host, dark: dark, state: "cancelling")
            } catch {
                await gate.release()
                await request.value
                throw error
            }
            store.reviews = [.init(plan: prepared)]
            await gate.release()
            await request.value
            host.layoutSubtreeIfNeeded()
            #expect(store.currentCleanupReviewPreparation == nil && !store.working)
            #expect(store.selectedFindings == [finding.id] && store.reviewPlan == nil && store.reviews.isEmpty && store.error == nil)
            #expect(await transport.requests(token).filter { $0.method == "POST" }.map(\.path) ==
                ["/api/v1/plans", "/api/v1/plans/cancelled-cleanup/discard"])
            #expect(AppLibraryFixture.views(host).contains { $0 === outline } && scroll.convert(scroll.bounds, to: host) == frame)
        }
    }

    private func captureCleanupPreparation(_ host: NSView, dark: Bool, state: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_CLEANUP_PREPARATION_RENDER_DIR"] else { return }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let bytes = try #require(bitmap.representation(using: .png, properties: [:]))
        let file = URL(fileURLWithPath: directory).appendingPathComponent("cleanup-\(state)-\(dark ? "dark" : "light").png")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: file)
    }

    @Test func failedRefreshRetainsTheRowsAndChecksUntilAReadSucceeds() async throws {
        try await fixture { store, _, token, _ in
            await store.load(force: true)
            let finding = try #require(store.findings.first)
            let beforeFailure = store.cleanupReviewScope
            store.selectedFindings = [finding.id]
            #expect(store.canReviewCleanupFindings)
            await ReviewFixtureTransport.shared.respondWith(token, path: "/findings", status: 503, data: Data(#"{"error":"Cleanup fixture is unavailable"}"#.utf8))
            await store.load(force: true)
            #expect(store.error == nil)
            #expect(store.findingsState.read.error?.contains("Cleanup fixture is unavailable") == true)
            #expect(store.cleanupReviewScope == beforeFailure)
            #expect(store.findings.contains(finding) && store.selectedFindings == [finding.id])
            #expect(!store.canReviewCleanupFindings)
            await ReviewFixtureTransport.shared.respondWith(token, path: "/findings", data: try JSONEncoder().encode(FindingsResponse(findings: [finding])))
            await store.load(force: true)
            #expect(store.findingsState.read.error == nil)
            #expect(store.findings == [finding] && store.selectedFindings == [finding.id])
            #expect(store.cleanupReviewScope != beforeFailure)
            #expect(store.canReviewCleanupFindings)
        }
    }

    @Test func invalidationAndIgnoredScopeRequireCurrentFindingsBeforeReview() async throws {
        try await fixture { store, _, token, _ in
            await store.load(force: true)
            #expect(store.canReviewCleanupFindings)
            store.invalidateResults()
            #expect(!store.findings.isEmpty && !store.canReviewCleanupFindings)
            await store.load(force: true)
            #expect(store.canReviewCleanupFindings)
            store.findingsState.showIgnored = true
            #expect(!store.canReviewCleanupFindings)
            await store.load()
            #expect(store.findingsState.read.includesIgnored)
            #expect(store.canReviewCleanupFindings)
            #expect(await ReviewFixtureTransport.shared.reads(token) == ["findings", "findings", "findings"])
        }
    }
}
