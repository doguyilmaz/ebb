import AppKit
import Combine
import EbbCore
import EbbRuntime
import Foundation
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class FolderDuplicatesIntegrationTests: XCTestCase {
    func testNativeFolderSearchPreviewsReviewedTrashAndUndoAgainstOwnedHelper() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard environment["EBB_FOLDER_STORE_PROBE"] == "1" else {
            throw XCTSkip("Run scripts/native-folder-store-smoke.py with an owned helper")
        }
        guard environment["EBB_SANDBOX"] == "1", let home = environment["EBB_HOME"],
              let rawPort = environment["EBB_PORT"], let port = Int(rawPort), (1...65535).contains(port) else {
            XCTFail("An owned sandbox home and port are required"); return
        }
        let root = URL(fileURLWithPath: home).resolvingSymlinksInPath()
        let temporaryRoot = URL(fileURLWithPath: "/private/tmp").resolvingSymlinksInPath()
        let fixture = root.deletingLastPathComponent()
        guard fixture.deletingLastPathComponent().path == temporaryRoot.path,
              fixture.lastPathComponent.hasPrefix("ebb-native-folder-store-"), root.lastPathComponent == "home" else {
            XCTFail("Refusing a non-temporary folder fixture: requested=\(home), resolved=\(root.path)"); return
        }
        let token = try String(contentsOf: root.appendingPathComponent(".local/state/ebb/ui-token"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/api/v1")), token: token)
        let status: Status = try await client.get("/status?connection=1")
        guard status.sandboxed, URL(fileURLWithPath: status.defaultRoot).resolvingSymlinksInPath() == root,
              status.last == nil, !status.scan.running else { XCTFail("Refusing a live or scanned helper"); return }
        let health: Health = try await client.get("/health")
        guard health.capabilities?.contains("independent-folder-duplicate-removal-v1") == true,
              health.capabilities?.contains("duplicate-copy-selection-v1") == true else {
            XCTFail("Helper lacks private folder review"); return
        }
        let selected = root.appendingPathComponent("Documents/Selected"), outside = root.appendingPathComponent("Documents/Outside")
        for directory in [selected, outside, root.appendingPathComponent(".Trash")] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        var expected: [String: Data] = [:], originals = Set<String>(), copies = Set<String>(), archives = Set<String>()
        for (extensionName, data) in try FolderIntegrationMedia.files() {
            XCTAssertGreaterThan(data.count, 1 << 20, "The real media must cross the private inventory threshold")
            for name in ["Original", "Copy", "Archive"] {
                let file = selected.appendingPathComponent(name + "." + extensionName)
                try data.write(to: file); expected[file.path] = data
                if name == "Original" { originals.insert(file.path) }
                else if name == "Copy" { copies.insert(file.path) }
                else { archives.insert(file.path) }
            }
            let other = outside.appendingPathComponent("Same content." + extensionName)
            try data.write(to: other); expected[other.path] = data
        }
        let store = EbbStore()
        store.connection = .ready(client); store.engineCapabilities = Set(health.capabilities ?? [])
        store.supportsReviewLifecycle = store.engineCapabilities.contains("review-lifecycle-v1")
        store.status = status; store.section = .duplicates; store.duplicateChoices.independentFolder = selected.path
        addTeardownBlock { await store.stop() }
        var ready = try await search(store)
        XCTAssertEqual(ready.result.groups.count, 2)
        XCTAssertTrue(ready.result.groups.allSatisfy { $0.copies.count == 3 })
        XCTAssertEqual(ready.inventory.problems, 0)
        let choices = store.duplicateChoices
        let comparison = DuplicateComparisonWorkspace(result: ready.result, matches: ready.result.groups, choices: choices,
            reveal: store.reveal, supportsCopyReview: store.supportsDuplicateCopySelection)
        let loader = DuplicatePreviewLoader()
        for group in ready.result.groups {
            let keeper = try XCTUnwrap(group.copies.first { originals.contains($0.path) })
            XCTAssertNotNil(keeper.stamp)
            let previewRequest = DuplicatePreviewRequest(path: keeper.path, logicalBytes: group.size, modified: keeper.mtime,
                resultTime: ready.result.time, stamp: keeper.stamp)
            let first = try await loader.load(previewRequest)
            XCTAssertGreaterThan(first.image.width, 0)
            XCTAssertGreaterThan(first.image.height, 0)
            if keeper.path.hasSuffix(".pdf") {
                XCTAssertEqual(first.pageCount, 2)
                let second = try await loader.load(previewRequest.selectingPage(2))
                XCTAssertNotEqual(first.image.dataProvider?.data as Data?, second.image.dataProvider?.data as Data?)
                let other = try XCTUnwrap(group.copies.first { copies.contains($0.path) })
                let otherRequest = DuplicatePreviewRequest(path: other.path, logicalBytes: group.size, modified: other.mtime,
                    resultTime: ready.result.time, stamp: other.stamp)
                let otherFirst = try await loader.load(otherRequest)
                let source = DuplicatePreviewState()
                let peer = DuplicatePreviewState()
                source.acceptVerifiedPDFFrame(.init(first, request: previewRequest))
                peer.acceptVerifiedPDFFrame(.init(otherFirst, request: otherRequest))
                let link = DuplicatePDFPageLink()
                link.attach(source, for: previewRequest)
                link.attach(peer, for: otherRequest)
                let opened = expectation(description: "Both engine-stamped copies turn to the second page")
                let observer = link.$status.dropFirst().filter { $0 == .idle }.sink { _ in opened.fulfill() }
                link.turn(from: previewRequest, to: otherRequest, page: 2)
                await fulfillment(of: [opened], timeout: 5)
                observer.cancel()
                for preview in [source, peer] {
                    XCTAssertEqual(preview.pageNumber, 2)
                    guard case let .ready(image, _) = preview.phase else { return XCTFail("The paired page did not open") }
                    let pixels = (image.representations.first as? NSBitmapImageRep)?.cgImage?.dataProvider?.data as Data?
                    XCTAssertEqual(pixels, second.image.dataProvider?.data as Data?)
                }
            } else { XCTAssertEqual(first.detail, "768 × 768") }
            choices.kept[group.id] = keeper.path
            let archive = try XCTUnwrap(group.copies.first { archives.contains($0.path) })
            comparison.reviewBinding(archive.path, in: group, revision: choices.resultRevision).wrappedValue = false
        }
        let filter = DuplicateResultFilter(query: "Original", category: .all, order: .name)
        let skipped = try XCTUnwrap(ready.result.groups.first { $0.id.hasSuffix(".png") })
        choices.include(false, group: skipped, revision: choices.resultRevision)
        let previousReady = ready
        let chosenKeepers = choices.kept, retainedCopies = choices.leftCopies
        ready = try await search(store)
        XCTAssertNotEqual(ready.id, previousReady.id)
        XCTAssertTrue(ready.result.groups.allSatisfy { $0.contentHash?.isEmpty == false })
        XCTAssertEqual(choices.kept, chosenKeepers)
        XCTAssertEqual(choices.leftCopies, retainedCopies)
        XCTAssertEqual(choices.skippedGroups, [skipped.id])
        XCTAssertTrue(choices.changedMatches.isEmpty)
        let projection = DuplicateResultProjectionCache().project(ready.result, filter: filter, keeping: choices.kept)
        let scope = DuplicateReviewScope(projection, skipping: choices.skippedGroups, keeping: choices.kept, leaving: choices.leftCopies)
        let reviewedIDs = scope.includedGroupIDs()
        let included = try XCTUnwrap(projection.groups.first { reviewedIDs.contains($0.id) })
        let keeper = try XCTUnwrap(choices.kept[included.id])
        let extra = try XCTUnwrap(included.copies.first { copies.contains($0.path) })
        let archive = try XCTUnwrap(included.copies.first { archives.contains($0.path) })
        XCTAssertEqual(scope.skippedCount, 1)
        XCTAssertEqual(scope.extraCopyCount, 1)
        XCTAssertEqual(scope.extraBytes, extra.bytes)
        XCTAssertEqual(projection.filterHits[included.id]?.first, keeper)
        XCTAssertFalse(extra.path.localizedCaseInsensitiveContains(filter.query))
        await store.reviewDuplicateMatches(ready.result, groups: reviewedIDs, draft: choices.reviewDraft)
        let filteredPlan = try XCTUnwrap(store.reviewPlan)
        XCTAssertEqual(filteredPlan.items.map(\.path), [extra.path])
        XCTAssertEqual(filteredPlan.duplicateKeepPaths, [keeper, archive.path])
        XCTAssertEqual(filteredPlan.items.first?.duplicateKeeperPath, keeper)
        try await store.discardReview(filteredPlan)
        XCTAssertNil(store.reviewPlan)
        choices.include(true, group: skipped, revision: choices.resultRevision)

        await store.reviewDuplicateMatches(ready.result, groups: Set(ready.result.groups.map(\.id)), draft: store.duplicateChoices.reviewDraft)
        XCTAssertNil(store.error)
        let plan = try XCTUnwrap(store.reviewPlan)
        XCTAssertTrue(plan.needsApproval)
        XCTAssertEqual(Set(plan.items.map(\.path)), copies)
        XCTAssertEqual(plan.duplicateKeepPaths.count, originals.count + archives.count)
        XCTAssertEqual(Set(plan.duplicateKeepPaths), originals.union(archives))
        XCTAssertEqual(plan.recordedDuplicateKeepers, originals)
        for item in plan.items {
            let paired = try XCTUnwrap(item.duplicateKeeperPath)
            XCTAssertEqual(URL(fileURLWithPath: paired).pathExtension, URL(fileURLWithPath: item.path).pathExtension)
        }
        XCTAssertTrue(plan.items.allSatisfy { $0.blocked == nil || $0.blocked == "" })
        do {
            let _: PlanResult = try await client.post("/plans/\(plan.id)/execute")
            XCTFail("An unapproved private review executed")
        } catch EbbClientError.http(let code, _, let reason) {
            XCTAssertEqual(code, 409); XCTAssertEqual(reason, "needs-approval")
        }
        let execution = try await store.execute(plan, approveOnly: false)
        let outcome = try XCTUnwrap(execution)
        XCTAssertEqual(outcome.result.done, 2, "\(outcome.result)")
        guard outcome.result.done == 2 else { return }
        XCTAssertFalse(outcome.requiresAttention)
        XCTAssertNil(store.folderDuplicateSearch.phase.ready)
        let history: OperationPageResponse = try await client.get("/ops/page")
        let entries = history.ops.filter { $0.planId == plan.id }
        XCTAssertEqual(entries.count, 2)
        XCTAssertTrue(entries.allSatisfy {
            $0.duplicateReview == DuplicateReviewReceipt(keptCount: plan.duplicateKeepPaths.count, locationsSaved: true)
        })
        let recordedLocations = try await client.duplicateReviewLocations(planID: plan.id, expectedCount: plan.duplicateKeepPaths.count)
        XCTAssertEqual(recordedLocations, plan.duplicateKeepPaths)
        for path in copies { XCTAssertFalse(FileManager.default.fileExists(atPath: path)) }
        for path in originals.union(archives) { XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path)), expected[path]) }
        for operation in outcome.result.ops { _ = try await client.restoreOperation(operation) }
        let restoredHistory: OperationPageResponse = try await client.get("/ops/page")
        let reversals = restoredHistory.ops.filter { $0.planId == plan.id && $0.action == "undo" }
        XCTAssertEqual(reversals.count, 2)
        XCTAssertTrue(reversals.allSatisfy { $0.duplicateReview == entries.first?.duplicateReview })
        for (path, data) in expected { XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path)), data) }
        store.reviewPlan = nil
        let reference = selected.appendingPathComponent("Original.png").path
        let referenceReady = try await search(store, reference: reference)
        XCTAssertEqual(referenceReady.result.referencePath, reference)
        XCTAssertEqual(referenceReady.result.groups.count, 1)
        if store.engineCapabilities.contains("small-folder-reference-duplicates-v1") {
            try await checkSmallReferences(in: selected, store: store, load: loader)
        }
        let final: Status = try await client.get("/status")
        XCTAssertNil(final.last); XCTAssertFalse(final.scan.running)
        await store.stop()
        let retired = try await client.folderDuplicates(id: referenceReady.id)
        XCTAssertEqual(retired.state, "cancelled")
        XCTAssertNil(retired.result)
        do {
            let selection = referenceReady.result.removalSelection(keeping: store.duplicateChoices.kept,
                including: Set(referenceReady.result.groups.map(\.id)))
            let _: Plan = try await client.post("/plans", body: PlanRequest(folderSearch: referenceReady.id,
                source: "ui", duplicates: selection))
            XCTFail("Stopped private search authorized a new review")
        } catch EbbClientError.http(let code, _, let reason) {
            XCTAssertEqual(code, 410); XCTAssertEqual(reason, "folder-search-expired")
        }
        print("ok    native folder search, guarded PNG/PDF previews, exact-keeper review, Trash/Undo and no global scan")
    }

    private func checkSmallReferences(in folder: URL, store: EbbStore, load: DuplicatePreviewLoader) async throws {
        for (fileType, data) in try FolderIntegrationMedia.files(side: 96) {
            XCTAssertLessThan(data.count, 1 << 20)
            let reference = folder.appendingPathComponent("Small original." + fileType)
            let copy = folder.appendingPathComponent("Small copy." + fileType)
            try data.write(to: reference)
            try data.write(to: copy)
            let ready = try await search(store, reference: reference.path)
            XCTAssertEqual(ready.result.minSize, UInt64(data.count))
            XCTAssertEqual(ready.result.referencePath, reference.path)
            XCTAssertEqual(ready.result.groups.count, 1)
            let group = try XCTUnwrap(ready.result.groups.first)
            XCTAssertEqual(group.copies.map(\.path), [reference.path, copy.path])
            let keeper = try XCTUnwrap(group.copies.first)
            let request = DuplicatePreviewRequest(path: keeper.path, logicalBytes: group.size, modified: keeper.mtime,
                resultTime: ready.result.time, stamp: keeper.stamp)
            let preview = try await load.load(request)
            XCTAssertGreaterThan(preview.image.width, 0)
            await store.reviewDuplicateMatches(ready.result, groups: [group.id], draft: store.duplicateChoices.reviewDraft)
            let plan = try XCTUnwrap(store.reviewPlan)
            XCTAssertTrue(plan.needsApproval)
            XCTAssertEqual(plan.items.map(\.path), [copy.path])
            XCTAssertEqual(plan.duplicateKeepPaths, [reference.path])
            try await store.discardReview(plan)

            let choices = store.duplicateChoices
            choices.keep(copy.path, in: group)
            await store.reviewDuplicateMatches(ready.result, groups: [group.id], draft: choices.reviewDraft)
            let swapped = try XCTUnwrap(store.reviewPlan)
            XCTAssertTrue(swapped.needsApproval)
            XCTAssertEqual(swapped.items.map(\.path), [reference.path])
            XCTAssertEqual(swapped.duplicateKeepPaths, [copy.path])
            try await store.discardReview(swapped)

            choices.includeCopy(false, path: reference.path, in: group, revision: choices.resultRevision)
            await store.reviewDuplicateMatches(ready.result, groups: [group.id], draft: choices.reviewDraft)
            XCTAssertNil(store.reviewPlan)
            XCTAssertEqual(try Data(contentsOf: reference), data)
            XCTAssertEqual(try Data(contentsOf: copy), data)
        }
        print("ok    sub-MiB PNG and PDF exact references, native previews and exact unapproved review")
    }

    private func search(_ store: EbbStore, reference: String? = nil) async throws -> FolderDuplicateReady {
        let finished = expectation(description: "Real helper completes native folder search")
        let observation = store.folderDuplicateSearch.$phase.dropFirst().sink { phase in
            if case .ready = phase { finished.fulfill() }
            else if case .failed = phase { finished.fulfill() }
        }
        await store.findDuplicates(minSize: 1 << 20, referencePath: reference)
        await fulfillment(of: [finished], timeout: 30); observation.cancel()
        return try XCTUnwrap(store.folderDuplicateSearch.phase.ready, "\(store.folderDuplicateSearch.phase)")
    }
}
