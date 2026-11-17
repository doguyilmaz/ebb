import AppKit
import Combine
import EbbCore
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ImageSearchIntegrationTests: XCTestCase {
    func testNativeImageWorkspaceAndGuardedPreviewsAgainstOwnedHelper() async throws {
        let env = ProcessInfo.processInfo.environment
        guard env["EBB_IMAGE_UI_PROBE"] == "1" else { throw XCTSkip("Run scripts/native-image-ui-smoke.py") }
        guard env["EBB_SANDBOX"] == "1", let home = env["EBB_HOME"], let rawPort = env["EBB_PORT"], let port = Int(rawPort), (1...65535).contains(port) else { XCTFail("Owned sandbox required"); return }
        let root = URL(fileURLWithPath: home).resolvingSymlinksInPath(), fixture = URL(fileURLWithPath: home).resolvingSymlinksInPath().deletingLastPathComponent()
        guard fixture.deletingLastPathComponent().path == URL(fileURLWithPath: "/private/tmp").resolvingSymlinksInPath().path, fixture.lastPathComponent.hasPrefix("ebb-native-image-ui-"), root.lastPathComponent == "home" else { XCTFail("Refusing non-owned fixture"); return }
        let token = try String(contentsOf: root.appendingPathComponent(".local/state/ebb/ui-token"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/api/v1")), token: token)
        let status: Status = try await client.get("/status"), health: Health = try await client.get("/health")
        guard status.sandboxed, URL(fileURLWithPath: status.defaultRoot).resolvingSymlinksInPath() == root, status.last == nil, !status.scan.running else { XCTFail("Refusing live/scanned helper"); return }
        let folder = root.appendingPathComponent("Pictures/Coastal journey")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var originals: [String: Data] = [:]
        for index in 0..<3 {
            let image = try ImageSearchLayoutFixture.image(index)
            let bitmap = try XCTUnwrap(image.representations.first as? NSBitmapImageRep)
            let bytes = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            let path = folder.appendingPathComponent(index == 0 ? "Reference.png" : "Edit \(index).png")
            try bytes.write(to: path); originals[path.path] = bytes
        }
        let store = EbbStore()
        store.connection = .ready(client); store.status = status; store.engineCapabilities = Set(health.capabilities ?? [])
        store.section = .duplicates; store.duplicateMode = .images
        let referencePath = folder.appendingPathComponent("Reference.png").path
        store.imageChoices.folder = folder.path; store.imageChoices.reference = referencePath
        addTeardownBlock { await store.stop() }
        let finished = expectation(description: "Visual search settled")
        let observer = store.imageSearch.$phase.sink {
            switch $0 { case .ready: finished.fulfill(); case .failed(_, let message): XCTFail(message); finished.fulfill(); default: break }
        }
        store.findSimilarImages(in: folder.path, referencePath: referencePath)
        await fulfillment(of: [finished], timeout: 30); observer.cancel()
        let result = try XCTUnwrap(store.imageSearch.phase.displayed)
        XCTAssertEqual(result.comparison.ranked.count, 2)
        let comparison = try XCTUnwrap(result.comparison.ranked.first?.candidate)
        async let first = store.imageSearch.loadPreview(result.comparison.reference, resultID: result.id)
        async let second = store.imageSearch.loadPreview(comparison, resultID: result.id)
        let pair = try await (first, second)
        XCTAssertGreaterThan(pair.0.image.width, 0); XCTAssertGreaterThan(pair.1.image.width, 0)
        let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, .light).background(EbbTheme.paper))
        defer { window.contentView = nil }
        let deadline = Date().addingTimeInterval(5)
        while AppLibraryFixture.views(host).compactMap({ $0 as? DuplicateImageInspectionView }).count != 2, Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000); host.layoutSubtreeIfNeeded()
        }
        XCTAssertEqual(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateImageInspectionView }.count, 2)
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: root.appendingPathComponent("comparison.png"))
        for (path, bytes) in originals { XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: path)), bytes) }
        let foreign = DuplicatePreviewRequest(path: root.appendingPathComponent("foreign.png").path, logicalBytes: comparison.logicalBytes, modified: comparison.modified, resultTime: comparison.resultTime, stamp: comparison.stamp)
        do { _ = try await store.imageSearch.loadPreview(foreign, resultID: result.id); XCTFail("Unowned preview admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .unverified) }
        try Data("owned changed file".utf8).write(to: URL(fileURLWithPath: comparison.path), options: .atomic)
        do { _ = try await store.imageSearch.loadPreview(comparison, resultID: result.id); XCTFail("Changed preview admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .changed) }
        await store.imageSearch.cancel().value
        do { _ = try await store.imageSearch.loadPreview(result.comparison.reference, resultID: result.id); XCTFail("Retired preview admitted") }
        catch { XCTAssertEqual(error as? DuplicatePreviewError, .unverified) }
        XCTAssertNil(store.reviewPlan); XCTAssertNil(store.status?.last)
        print("ok    native visual workspace, paired guarded previews, changed/unowned/retired rejection")
    }
}
