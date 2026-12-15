import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PlanReviewSearchTests: XCTestCase {
    func testOpenReviewKeepsItsGeometryWhileCheckingTheOriginalLocation() throws {
        let root = "/Studio"
        let identity = "original"
        let plan = Plan(id: "open-bound-review", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: [.init(path: root + "/Preview.bin", safety: "caution", action: .init(kind: "trash"))],
                        bytes: 4096, needsApproval: true, scanLocation: .init(path: root, identity: identity))
        for scheme in [ColorScheme.light, .dark] {
            let store = EbbStore()
            store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "owned-review-layout"))
            store.engineCapabilities.formUnion(["bound-scan-root-v1", "review-lifecycle-v1"])
            store.status = Status(version: "0.8.593", scan: .init(running: false),
                last: .init(id: "owned", time: "", root: root, rootIdentity: identity), defaultRoot: root,
                fullDiskAccess: true, access: .init(kind: "app"), askAvailable: false, sandboxed: true)
            store.reviewPlan = plan
            let (host, window) = AppLibraryFixture.mount(
                PlanReviewView(store: store, plan: plan, approveOnly: false).environment(\.colorScheme, scheme),
                size: CGSize(width: 820, height: 450), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["Preview.bin", "Check connection", "Checking", "Choose location", "Move 1 item to Trash"]
            let initial = try RenderedViewText.frames(in: host, labels: labels)
            let initialItem = try XCTUnwrap(initial["Preview.bin"])
            let initialConfirm = try XCTUnwrap(initial["Move 1 item to Trash"])
            for phase in ["denied", "checking", "replaced", "ready"] {
                store.liveScan.savedLocationIssue = switch phase {
                case "denied", "checking": .diagnosed(root, .accessDenied)
                case "replaced": .changed(root)
                default: nil
                }
                store.liveScan.checkingSavedLocation = phase == "checking"
                host.layoutSubtreeIfNeeded()
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                XCTAssertEqual(try XCTUnwrap(frames["Preview.bin"]).midY, initialItem.midY, accuracy: 2)
                XCTAssertEqual(try XCTUnwrap(frames["Move 1 item to Trash"]).midY, initialConfirm.midY, accuracy: 2)
                XCTAssertEqual(frames["Check connection"] != nil, phase == "denied", phase)
                if phase == "checking" { XCTAssertNotNil(frames["Checking"]) }
                if phase == "denied" || phase == "replaced" {
                    XCTAssertLessThan(try XCTUnwrap(frames["Choose location"]).maxX,
                                      try XCTUnwrap(frames["Move 1 item to Trash"]).minX)
                }
            }
        }
    }

    func testFindsRecordedPathsAndTitlesWithoutMergingSameNamedItems() {
        let items = [
            PlanItem(path: "/Studio/North/Résumé.pdf", safety: "caution", action: .init(kind: "trash")),
            PlanItem(path: "/Studio/South/Résumé.pdf", safety: "regenerable", action: .init(kind: "delete"), blocked: "Protected"),
            PlanItem(path: "/Studio/.Trash", title: "Studio Trash contents", safety: "caution", action: .init(kind: "empty-trash")),
            PlanItem(path: "/Studio/session.recent", safety: "caution", action: .init(kind: "trash"),
                     appContext: .init(name: "Harbor", role: "data", relation: "recent-documents"))
        ]
        XCTAssertNil(PlanReviewFilter(query: " \n ", items: items))
        XCTAssertEqual(PlanReviewFilter(query: " RESUME.PDF ", items: items)?.indices, [0, 1])
        XCTAssertEqual(PlanReviewFilter(query: "/Studio/South/Résumé.pdf", items: items)?.groups, [.kept: [1]])
        XCTAssertEqual(PlanReviewFilter(query: "Studio Trash contents", items: items)?.groups, [.permanent: [2]])
        XCTAssertEqual(PlanReviewFilter(query: "Recent documents", items: items)?.groups, [.trash: [3]])
        XCTAssertEqual(PlanReviewFilter(query: "/Studio/West", items: items)?.indices, [])
    }

    func testBackgroundSearchKeepsExactIndexAndHonorsCancellation() async {
        let count = PlanReviewFilter.backgroundThreshold
        let items = (0..<count).map { index in
            PlanItem(path: "/Studio/Outtakes \(index)/Take.mov", safety: "caution", action: .init(kind: "trash"))
        }
        let query = "/Outtakes \(count - 1)/"
        let match = await PlanReviewFilter.searchInBackground(query: query, items: items)
        XCTAssertEqual(match?.query, query)
        XCTAssertEqual(match?.groups, [.trash: [count - 1]])

        let cancellation = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await PlanReviewFilter.searchInBackground(query: "Take.mov", items: items)
        }
        let cancelledMatch = await cancellation.value
        XCTAssertNil(cancelledMatch)
    }

    func testOnlyRunnableActionsWithoutUndoHiddenBySearchBlockConfirmation() {
        let items = [
            PlanItem(path: "/Studio/Targets/Footage/Opening Shot.mov", safety: "caution", action: .init(kind: "trash")),
            PlanItem(path: "/Studio/Targets/Generated/Render Cache/Proxy.mov", safety: "regenerable", action: .init(kind: "delete")),
            PlanItem(path: "/Studio/Targets/Generated/.Trash", title: "Studio Trash contents", safety: "caution", action: .init(kind: "empty-trash")),
            PlanItem(path: "/Studio/Targets/Generated/Tools/Runtime Support", safety: "regenerable", action: .init(kind: "command")),
            PlanItem(path: "/Studio/Targets/Generated/Tools/Other data", safety: "caution", action: .init(kind: "another-action")),
            PlanItem(path: "/Studio/Protected/Library", safety: "caution", action: .init(kind: "manual")),
            PlanItem(path: "/Studio/Originals/Camera Master.mov", safety: "caution", action: .init(kind: "delete"), blocked: "Protected original")
        ]
        let plan = Plan(id: "permanent-actions", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: items, bytes: 0, needsApproval: true)
        let actions = PlanActionSummary(plan: plan)
        func hidden(_ query: String) -> PlanActionSummary.HiddenActions? {
            actions.actionsOutsideSearch(.init(query: query, items: items))
        }
        XCTAssertNil(actions.actionsOutsideSearch(nil))
        XCTAssertNil(hidden("/Studio/Targets/"), "Actions that leave files in place do not gate confirmation")
        XCTAssertEqual(hidden("Render Cache"), .init(total: 4, permanent: 1, withoutUndo: 3))
        XCTAssertEqual(hidden("Studio Trash contents"), .init(total: 4, permanent: 1, withoutUndo: 3))
        XCTAssertEqual(hidden("Opening Shot"), .init(total: 4, permanent: 2, withoutUndo: 4))
        XCTAssertEqual(hidden("Opening Shot")?.blocksConfirmation, true)
        XCTAssertEqual(hidden("/Generated/"), .init(total: 1, permanent: 0, withoutUndo: 0))
        XCTAssertEqual(hidden("/Generated/")?.blocksConfirmation, false)
    }

    func testSearchCannotHideAHelperStopBehindAnOrdinaryTrashMove() throws {
        let items = [
            PlanItem(path: "/Studio/cache", safety: "caution", action: .init(kind: "trash")),
            PlanItem(path: "/Studio/active.plist", safety: "caution", action: .init(kind: "trash", unload: true)),
            PlanItem(path: "/Studio/protected.plist", safety: "caution", action: .init(kind: "trash", unload: true), blocked: "Kept")
        ]
        let plan = Plan(id: "review-helpers", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: items, needsApproval: true)
        let actions = PlanActionSummary(plan: plan)
        func hidden(_ query: String) throws -> PlanActionSummary.HiddenActions {
            try XCTUnwrap(actions.actionsOutsideSearch(.init(query: query, items: items)))
        }
        XCTAssertTrue(try hidden("cache").blocksConfirmation)
        XCTAssertEqual(try hidden("cache").total, 1)
        XCTAssertEqual(try hidden("cache").helperStops, 1)
        XCTAssertFalse(try hidden("active.plist").blocksConfirmation)
        XCTAssertTrue(actions.needsCaution)
        XCTAssertTrue(actions.recoveryNote?.contains("restart") == true)
        let mixedItems = items + [PlanItem(path: "/Studio/delete", safety: "caution", action: .init(kind: "delete"))]
        let mixed = PlanActionSummary(plan: Plan(id: "mixed-helper", created: "", expires: "", source: "ui", items: mixedItems))
        let outside = try XCTUnwrap(mixed.actionsOutsideSearch(.init(query: "cache", items: mixedItems)))
        XCTAssertEqual(outside.total, 2)
        XCTAssertEqual(outside.permanent, 1)
        XCTAssertEqual(outside.helperStops, 1)
        XCTAssertTrue(mixed.mixedRecoveryEffects.contains { $0.caution && $0.message.contains("helpers stop") })
        let blocked = PlanActionSummary(plan: Plan(id: "protected-helper", created: "", expires: "", source: "ui",
                                                   items: [items[0], items[2]]))
        XCTAssertFalse(blocked.needsCaution)
        XCTAssertNil(blocked.actionsOutsideSearch(.init(query: "cache", items: [items[0], items[2]])))
    }

    func testHelperOutsideSearchCanBeRevealedInBothApprovalModes() throws {
        let items = (1...12).map { index in
            PlanItem(path: "/Studio/Cache/part-\(index)", safety: "regenerable", action: .init(kind: "trash"))
        } + [PlanItem(path: "/Studio/LaunchAgents/worker.plist", safety: "caution", action: .init(kind: "trash", unload: true))]
        let plan = Plan(id: "helper-search", created: "", expires: "2100-01-01T00:00:00Z", source: "ui", items: items, needsApproval: true)
        for approveOnly in [false, true] {
            let (host, window) = AppLibraryFixture.mount(PlanReviewView(store: EbbStore(), plan: plan, approveOnly: approveOnly),
                                                        size: CGSize(width: 820, height: 640))
            defer { window.contentView = nil }
            let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            let search = try XCTUnwrap(field.action)
            let confirmation = approveOnly ? "Approve for client" : "Move 13 items to Trash"
            let labels = ["helper may stop", "Show all to continue", confirmation]
            let initial = try XCTUnwrap(RenderedViewText.frames(in: host, labels: labels)[confirmation])
            for query in ["Cache", "worker.plist", ""] {
                field.stringValue = query
                XCTAssertTrue(NSApp.sendAction(search, to: field.target, from: field))
                host.layoutSubtreeIfNeeded()
                let visible = try RenderedViewText.frames(in: host, labels: labels)
                XCTAssertEqual(visible["helper may stop"] != nil, query == "Cache")
                XCTAssertEqual(visible["Show all to continue"] != nil, query == "Cache")
                XCTAssertEqual(try XCTUnwrap(visible[confirmation]).midY, initial.midY, accuracy: 2)
            }
        }
    }

    func testSearchWithOnlyKeptOrUnmatchedRowsCannotRunHiddenTrashMoves() throws {
        let items = [
            PlanItem(path: "/Studio/Trash A", safety: "caution", action: .init(kind: "trash")),
            PlanItem(path: "/Studio/Trash B", safety: "caution", action: .init(kind: "trash")),
            PlanItem(path: "/Studio/Master", safety: "caution", action: .init(kind: "trash"), blocked: "Protected")
        ]
        let actions = PlanActionSummary(plan: Plan(id: "hidden-moves", created: "", expires: "", source: "ui", items: items))
        for query in ["Master", "missing"] {
            let hidden = try XCTUnwrap(actions.actionsOutsideSearch(.init(query: query, items: items)))
            XCTAssertEqual(hidden.total, 2)
            XCTAssertEqual(hidden.withoutUndo, 0)
            XCTAssertTrue(hidden.blocksConfirmation)
        }
        let partial = try XCTUnwrap(actions.actionsOutsideSearch(.init(query: "Trash A", items: items)))
        XCTAssertFalse(partial.blocksConfirmation)
    }

    func testHiddenTrashMovesOfferReturnToFullReviewForLocalAndClientConfirmation() throws {
        let items = (1...12).map { index in
            PlanItem(path: "/Studio/Take-\(index).mov", safety: "caution", action: .init(kind: "trash"))
        } + [PlanItem(path: "/Studio/Master.mov", safety: "caution", action: .init(kind: "trash"), blocked: "Protected")]
        let plan = Plan(id: "trash-and-kept", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: items, needsApproval: true)
        for approveOnly in [false, true] {
            let (host, window) = AppLibraryFixture.mount(PlanReviewView(store: EbbStore(), plan: plan, approveOnly: approveOnly),
                                                        size: CGSize(width: 820, height: 640))
            defer { window.contentView = nil }
            let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            let search = try XCTUnwrap(field.action)
            let confirm = approveOnly ? "Approve for client" : "Move 12 items to Trash"
            for query in ["Master", "Missing", ""] {
                field.stringValue = query
                XCTAssertTrue(NSApp.sendAction(search, to: field.target, from: field))
                host.layoutSubtreeIfNeeded()
                let visible = try RenderedViewText.frames(in: host, labels: [confirm, "12 actions outside search",
                    "Show all to continue", "No matching files or locations", "Master.mov", "Take-1.mov"])
                XCTAssertNotNil(visible[confirm])
                XCTAssertEqual(visible["Show all to continue"] != nil, !query.isEmpty)
                XCTAssertEqual(visible["12 actions outside search"] != nil, !query.isEmpty)
                if query == "Master" { XCTAssertNotNil(visible["Master.mov"]) }
                if query == "Missing" { XCTAssertNotNil(visible["No matching files or locations"]) }
                if query.isEmpty { XCTAssertNotNil(visible["Take-1.mov"]) }
            }
        }
    }

    func testPendingSearchKeepsLastVerifiedRowsAndShowsARecoveryAction() async throws {
        let items = (0..<PlanReviewFilter.backgroundThreshold).map { index in
            let filename = index == 0 ? "Opening Shot.mov" : "Render-\(index).mov"
            return PlanItem(path: "/Studio/Footage/\(filename)", bytes: 4096, safety: "caution",
                            action: .init(kind: index == 1 ? "delete" : "trash"))
        }
        let plan = Plan(id: "large-review", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: items, bytes: 8_388_608, needsApproval: true)
        let (host, window) = AppLibraryFixture.mount(
            PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false),
            size: CGSize(width: 820, height: 640))
        defer { window.contentView = nil }
        let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
        let action = try XCTUnwrap(field.action)
        func search(_ query: String) {
            field.stringValue = query
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
        }
        let pendingLabel = "Checking hidden actions"
        let activeRow = "Opening Shot.mov"
        let initial = try RenderedViewText.frames(in: host, labels: [activeRow, "Cancel"])
        search("Opening Shot")
        let pending = try RenderedViewText.frames(in: host, labels: [pendingLabel, "Show all", activeRow, "Cancel"])
        XCTAssertNotNil(pending[pendingLabel])
        XCTAssertNotNil(pending["Show all"])
        XCTAssertEqual(try XCTUnwrap(pending["Cancel"]).midX,
                       try XCTUnwrap(initial["Cancel"]).midX, accuracy: 2)
        XCTAssertEqual(try XCTUnwrap(pending[activeRow]).midY,
                       try XCTUnwrap(initial[activeRow]).midY, accuracy: 2)

        func waitForText(_ label: String) async throws -> Bool {
            for _ in 0..<40 {
                try await Task.sleep(nanoseconds: 25_000_000)
                host.layoutSubtreeIfNeeded()
                if try RenderedViewText.frames(in: host, labels: [label])[label] != nil { return true }
            }
            return false
        }
        let firstSearchResolved = try await waitForText("1 permanent deletion")
        XCTAssertTrue(firstSearchResolved)
        search("Render-1925")
        let replacesEarlier = try RenderedViewText.frames(in: host, labels: [pendingLabel, activeRow, "Render-1925.mov"])
        XCTAssertNotNil(replacesEarlier[pendingLabel])
        XCTAssertNotNil(replacesEarlier[activeRow], "Keep the last result while its replacement is pending")
        XCTAssertNil(replacesEarlier["Render-1925.mov"])
        let secondSearchResolved = try await waitForText("Render-1925.mov")
        XCTAssertTrue(secondSearchResolved)
        search("No such footage")
        search("")
        let restored = try RenderedViewText.frames(in: host, labels: [pendingLabel, activeRow, "No matching files"])
        XCTAssertNil(restored[pendingLabel])
        XCTAssertNotNil(restored[activeRow])
        XCTAssertNil(restored["No matching files"])
    }

    func testInitialReviewShowsThePermanentTargetEvenAfterHundredsOfTrashItemsInThePlan() throws {
        let items = (0..<320).map {
            PlanItem(path: "/Fixtures/Camera originals/Take-\($0).mov", bytes: 4096, safety: "caution", action: .init(kind: "trash"))
        } + [
            PlanItem(path: "/Fixtures/Generated Previews/Harbor cache", bytes: 4096, safety: "regenerable", action: .init(kind: "delete"))
        ]
        let plan = Plan(id: "large-mixed-review", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: items, bytes: 1_314_816, needsApproval: true)
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let (host, window) = AppLibraryFixture.mount(PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false),
                size: CGSize(width: 820, height: 640), appearance: NSAppearance(named: name))
            defer { window.contentView = nil }
            let frames = try RenderedViewText.frames(in: host, labels: ["Harbor cache", "Take-0.mov", "Delete permanently", "Delete 1 and move 320 to Trash"], retryMissing: true)
            let permanent = try XCTUnwrap(frames["Harbor cache"], name.rawValue)
            let trash = try XCTUnwrap(frames["Take-0.mov"], name.rawValue)
            let action = try XCTUnwrap(frames["Delete permanently"])
            XCTAssertEqual(permanent.midY, action.midY, accuracy: 3)
            XCTAssertTrue(host.isFlipped ? permanent.maxY < trash.minY : permanent.minY > trash.maxY)
            XCTAssertNotNil(frames["Delete 1 and move 320 to Trash"], name.rawValue)
            XCTAssertEqual(PlanActionSummary(plan: plan).itemIndices[.permanent], [320])
        }
    }

    func testFilteredItemsKeepTheFullScopeAndFooterInPlace() async throws {
        let firstTitle = "Opening Shot.mov"
        let items = (0..<12).map { index in
            let title = index == 0 ? firstTitle : "Take \(index).mov"
            return PlanItem(path: "/Studio/Outtakes/\(title)", bytes: 4096, safety: "caution", action: .init(kind: "trash"))
        } + [
            PlanItem(path: "/Volumes/Studio/Harbor Documentary/Finishing/April Delivery/Render Cache/Proxy-Target.mov",
                     bytes: 4096, safety: "regenerable", action: .init(kind: "delete")),
            PlanItem(path: "/Studio/Originals/Director Master.mov", bytes: 4096, safety: "caution",
                     action: .init(kind: "delete"), blocked: "Protected original")
        ]
        let plan = Plan(id: "searchable", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: items, bytes: 53_248, needsApproval: true)
        for scheme in [ColorScheme.light, .dark] {
            let (host, window) = AppLibraryFixture.mount(
                PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme),
                size: CGSize(width: 820, height: 640), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            let action = try XCTUnwrap(field.action)
            let controls = ["File and location", "Delete 1 and move 12 to Trash", "Cancel"]
            let trashEstimate = "\(DiskFormat.bytes(12 * 4096)) estimated"
            let singleEstimate = "\(DiskFormat.bytes(4096)) estimated"
            let before = try RenderedViewText.frames(in: host, labels: controls + ["14 items in review", firstTitle, "12 items", trashEstimate])
            XCTAssertNotNil(before["14 items in review"])
            XCTAssertNotNil(before[firstTitle])
            XCTAssertNotNil(before["12 items"])
            XCTAssertNotNil(before[trashEstimate])

            field.stringValue = "Render Cache"
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            let shown = "remain in this review"
            let filtered = try RenderedViewText.frames(in: host, labels: controls + [shown, "Proxy-Target.mov", "Delete permanently", firstTitle, "Show all to continue", singleEstimate, trashEstimate])
            XCTAssertNotNil(filtered[shown])
            XCTAssertNotNil(filtered["Proxy-Target.mov"])
            XCTAssertNotNil(filtered["Delete permanently"])
            XCTAssertNotNil(filtered[singleEstimate])
            XCTAssertNil(filtered[trashEstimate])
            XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["12 actions outside search"])["12 actions outside search"])
            XCTAssertNil(filtered[firstTitle])
            XCTAssertNil(filtered["Show all to continue"], "The permanent action is already shown")
            for label in controls {
                let initial = try XCTUnwrap(before[label], label)
                let current = try XCTUnwrap(filtered[label], label)
                XCTAssertEqual(initial.midX, current.midX, accuracy: 2, label)
                XCTAssertEqual(initial.midY, current.midY, accuracy: 2, label)
            }

            field.stringValue = "Opening Shot"
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            let visibleSize = try RenderedViewText.frames(in: host, labels: [singleEstimate, trashEstimate])
            XCTAssertNotNil(visibleSize[singleEstimate])
            XCTAssertNil(visibleSize[trashEstimate])
            let footer = CGRect(x: 0, y: host.isFlipped ? 566 : 0, width: 820, height: 74)
            let scope = try RenderedViewText.frames(in: host, labels: ["12 hidden", "1 permanent deletion", "Delete 1 and move 12 to Trash", "Show all to continue"], region: footer)
            XCTAssertNotNil(scope["12 hidden"])
            XCTAssertNotNil(scope["1 permanent deletion"], "The runnable permanent action must remain visible; the protected original is excluded")
            XCTAssertNotNil(scope["Delete 1 and move 12 to Trash"])
            XCTAssertNotNil(scope["Show all to continue"])
            let gap = try RenderedViewPixels.horizontalInkGap(in: host, from: XCTUnwrap(scope["1 permanent deletion"]),
                                                              to: XCTUnwrap(scope["Show all to continue"]))
            XCTAssertGreaterThanOrEqual(gap, 8)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_MIXED_REVIEW_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let file = "filtered-review-\(scheme == .dark ? "dark" : "light").png"
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: directory).appendingPathComponent(file))
            }

            field.stringValue = "Outtakes"
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            let onlyPermanent = try RenderedViewText.frames(in: host, labels: ["1 hidden", "1 permanent deletion"], region: footer)
            XCTAssertNotNil(onlyPermanent["1 hidden"])
            XCTAssertNotNil(onlyPermanent["1 permanent deletion"])

            field.stringValue = "No such target"
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            let empty = try RenderedViewText.frames(in: host, labels: ["No matching files or locations", "Delete 1 and move 12 to Trash", "13 hidden"])
            XCTAssertNotNil(empty["No matching files or locations"])
            XCTAssertNotNil(empty["Delete 1 and move 12 to Trash"])
            XCTAssertNotNil(empty["13 hidden"])

            field.stringValue = ""
            XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
            host.layoutSubtreeIfNeeded()
            let restored = try RenderedViewText.frames(in: host, labels: ["14 items in review", firstTitle, "actions outside search"])
            XCTAssertNotNil(restored["14 items in review"])
            XCTAssertNotNil(restored[firstTitle])
            XCTAssertNil(restored["actions outside search"])
        }
    }

    func testSearchRevealsHiddenCleanupToolsBeforeConfirmation() throws {
        let filename = "Q3 Freigabe – Montréal (revised) [archive].mov"
        let toolLocation = "RuntimeSupport"
        let items = (0..<12).map { index in
            PlanItem(path: "/Studio/Outtakes/\(index == 0 ? filename : "Take \(index).mov")",
                     bytes: 4096, safety: "caution", action: .init(kind: "trash"))
        } + [
            PlanItem(path: "/Studio/Library/Developer/CoreSimulator/Caches/\(toolLocation)",
                     bytes: 4096, safety: "regenerable", action: .init(kind: "command")),
            PlanItem(path: "/Studio/Protected/原本.mov", bytes: 4096, safety: "caution",
                     action: .init(kind: "delete"), blocked: "Protected original")
        ]
        let plan = Plan(id: "search-with-tool", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: items, bytes: 53_248, needsApproval: true)
        for scheme in [ColorScheme.light, .dark] {
            let (host, window) = AppLibraryFixture.mount(
                PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme),
                size: CGSize(width: 820, height: 640), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            let action = try XCTUnwrap(field.action)
            func search(_ query: String) {
                field.stringValue = query
                XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
                host.layoutSubtreeIfNeeded()
            }
            let footer = CGRect(x: 0, y: host.isFlipped ? 566 : 0, width: 820, height: 74)
            let confirmation = "Clean up 13 items"
            let initial = try RenderedViewText.frames(in: host, labels: [confirmation], region: footer)
            search("Outtakes")
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_MIXED_REVIEW_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let file = "hidden-cleanup-tool-\(scheme == .dark ? "dark" : "light").png"
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: directory).appendingPathComponent(file))
            }
            let filtered = try RenderedViewText.frames(in: host, labels: ["1 hidden", "1 without Undo", "Show all to continue", confirmation], region: footer)
            XCTAssertNotNil(filtered["1 hidden"])
            XCTAssertNotNil(filtered["1 without Undo"])
            XCTAssertNotNil(filtered["Show all to continue"])
            XCTAssertEqual(try XCTUnwrap(filtered[confirmation]).midY, try XCTUnwrap(initial[confirmation]).midY, accuracy: 2)
            let gap = try RenderedViewPixels.horizontalInkGap(in: host, from: XCTUnwrap(filtered["1 without Undo"]),
                                                              to: XCTUnwrap(filtered["Show all to continue"]))
            XCTAssertGreaterThanOrEqual(gap, 8)
            XCTAssertLessThan(try XCTUnwrap(filtered["Show all to continue"]).maxX, try XCTUnwrap(filtered[confirmation]).minX)

            search(toolLocation)
            let onlyTool = try RenderedViewText.frames(in: host, labels: [toolLocation, "12 actions outside search", "Show all to continue"])
            XCTAssertNotNil(onlyTool[toolLocation])
            XCTAssertNotNil(onlyTool["12 actions outside search"])
            XCTAssertNil(onlyTool["Show all to continue"])
        }
    }
}
