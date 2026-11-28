import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class AppRemovalReviewScopeTests: XCTestCase {
    private let app = "/Applications/Studio.app"
    private let data = "/Users/fixture/Library/Application Support/Studio"
    private let preference = "/Users/fixture/Library/Preferences/org.example.studio.plist"

    func testMismatchedAppReviewIsDiscardedAndCannotReturnThroughSavedReviews() async throws {
        let sameSpelling = preference.replacingOccurrences(of: "studio", with: "studi\u{006F}\u{0301}")
        let selected = [app, preference]
        let cases: [(String, Plan)] = [
            ("another file", plan([item(app), item(data)])),
            ("missing file", plan([item(app)])),
            ("duplicate", plan([item(app), item(preference), item(preference)])),
            ("permanent action", plan([item(app), item(preference, kind: "delete")])),
            ("unexpected helper stop", plan([item(app), PlanItem(path: preference, safety: "caution",
                action: .init(kind: "trash", unload: true))])),
            ("unexpected source", plan([item(app), item(preference)], source: "native-left-behind")),
            ("preapproved", plan([item(app), item(preference)], approved: true)),
            ("no approval", plan([item(app), item(preference)], needsApproval: false)),
            ("different app scope", plan([item(app), item(preference)], scope: .init(name: "Studio",
                path: "/Volumes/Other/Studio.app", applicationMissing: false, complete: true))),
            ("target still marked outside", plan([item(app), item(preference)], scope: .init(name: "Studio",
                path: app, applicationMissing: false, complete: true, outside: [
                    .init(path: preference, reason: "Kept by this review", disposition: "kept")
                ])))
        ]
        for (scenario, response) in cases {
            try await withReview(response, keepSaved: true) { store, token in
                await store.plan(.init(app: app, appPaths: selected, source: "native-apps"))
                XCTAssertNil(store.reviewPlan, scenario)
                XCTAssertTrue(store.reviews.isEmpty, scenario)
                XCTAssertEqual(store.error, "The review returned different files or actions. Check your app selection and try again.", scenario)
                XCTAssertNil(store.busyAction, scenario)
                await store.refreshReviews()
                XCTAssertTrue(store.reviews.isEmpty, scenario)
                await store.openReview(.init(plan: response))
                XCTAssertNil(store.reviewPlan, scenario)
                let requests = await ReviewFixtureTransport.shared.requests(token)
                XCTAssertEqual(requests.map(\.path), ["/api/v1/health", "/api/v1/plans", "/api/v1/plans/fixture/discard", "/api/v1/reviews"], scenario)
                let submitted = try XCTUnwrap(requests.first(where: { $0.path == "/api/v1/plans" }))
                XCTAssertEqual(try JSONDecoder().decode(PlanRequest.self, from: submitted.body).appPaths, selected)
            }
        }
        let decomposed = sameSpelling
        let composed = decomposed.precomposedStringWithCanonicalMapping
        XCTAssertEqual(decomposed, composed)
        XCTAssertFalse(decomposed.utf8.elementsEqual(composed.utf8))
        try await withReview(plan([item(app), item(composed)])) { store, _ in
            await store.plan(.init(app: app, appPaths: [app, decomposed], source: "native-apps"))
            XCTAssertNil(store.reviewPlan)
        }
    }

    func testExactTargetsAllowManualItemsAndCollapseAnExplicitlySelectedChild() async throws {
        let ready = plan([item(preference), item(data), item(app, kind: "manual")])
        try await withReview(ready) { store, token in
            await store.plan(.init(app: app, appPaths: [app, data, data + "/child", preference], source: "native-apps"))
            XCTAssertEqual(store.reviewPlan, ready)
            XCTAssertEqual(store.reviews.map(\.id), [ready.id])
            XCTAssertNil(store.error)
            let requests = await ReviewFixtureTransport.shared.requests(token)
            XCTAssertEqual(requests.map(\.path), ["/api/v1/health", "/api/v1/plans"])
        }
        let manualOnly = plan([item(app, kind: "manual")], needsApproval: false)
        try await withReview(manualOnly) { store, _ in
            await store.plan(.init(app: app, appPaths: [app], source: "native-apps"))
            XCTAssertEqual(store.reviewPlan, manualOnly)
        }
    }

    private func item(_ path: String, kind: String = "trash") -> PlanItem {
        .init(path: path, safety: "caution", action: .init(kind: kind))
    }

    private func plan(_ items: [PlanItem], source: String = "native-apps", approved: Bool = false,
                      needsApproval: Bool = true, scope: AppReviewScope? = nil) -> Plan {
        Plan(id: "fixture", created: "", expires: "2100-01-01T00:00:00Z", source: source, items: items,
             needsApproval: needsApproval, approved: approved, appReview: scope)
    }

    private func withReview(_ plan: Plan, keepSaved: Bool = false,
                            run: (EbbStore, String) async throws -> Void) async throws {
        let token = "app-review-scope-" + UUID().uuidString
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let store = EbbStore()
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session))
        store.supportsReviewLifecycle = true
        let health = Health(ok: true, version: "0.8.513", allowed: true, capabilities: ["selective-app-removal-v1"])
        await transport.respondWith(token, path: "/health", data: try JSONEncoder().encode(health))
        await transport.respondWith(token, method: "POST", path: "/plans", data: try JSONEncoder().encode(plan))
        if keepSaved {
            let list = ReviewsResponse(reviews: [.init(plan: plan)])
            await transport.respondWith(token, path: "/reviews", data: try JSONEncoder().encode(list))
            await transport.respondWith(token, path: "/reviews/fixture", data: try JSONEncoder().encode(list.reviews[0]))
            await transport.respondWith(token, method: "POST", path: "/plans/fixture/discard",
                                        status: 503, data: Data(#"{"error":"Retry later"}"#.utf8))
        }
        do { try await run(store, token) }
        catch {
            await store.stop()
            await transport.unregister(token)
            throw error
        }
        await store.stop()
        await transport.unregister(token)
    }
}
