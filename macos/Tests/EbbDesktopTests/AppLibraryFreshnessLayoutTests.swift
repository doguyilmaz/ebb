import AppKit
import Combine
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppLibraryFreshnessLayoutTests: XCTestCase {
    func testStatusProgressAndLongDetailsKeepThePopoverAndLibraryFramesStable() async throws {
        var popoverFrame: CGRect?, frames: [String: CGRect] = [:]
        for variant in ["off", "preparing", "watching", "refreshing", "partial", "failed"] {
            let fixture = AppLibraryFeedFixture(omittedPaths: ["/owned/Unavailable"]), gate = ReviewResponseGate(endpoint: "refresh"), opening = AppLibraryStopGate()
            let message = String(repeating: "Owned unavailable location · 東京/Arşiv\n", count: 1000)
            let failure = NSError(domain: "OwnedFixture", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
            let state = AppLibraryFreshnessState(open: { _ in
                if variant == "preparing" { await opening.wait() }
                if variant == "failed" { throw failure }; return fixture.feed
            })
            let settled = expectation(description: "Fixture status " + variant)
            var reported = false
            let subscription = state.$phase.sink { phase in
                guard !reported else { return }
                if variant == "preparing" && phase == .preparing || variant == "refreshing" && phase == .refreshing || ["off", "watching"].contains(variant) && phase == .watching || ["partial", "failed"].contains(variant) && phase.needsAttention { reported = true; settled.fulfill() }
            }
            let observing = Task { await state.observe(paths: ["/owned/Apps"]) {
                if variant == "refreshing" { await gate.pause("refresh") }
                return variant == "partial" ? .incomplete([ApplicationCatalogueIssue(path: "/owned/Unavailable", message: "Owned inaccessible folder")]) : .updated
            } }
            fixture.continuation.yield(.initial)
            await fulfillment(of: [settled], timeout: 2); subscription.cancel()
            if variant == "off" { await state.stop(); await observing.value }
            XCTAssertEqual(state.phase.needsAttention, ["partial", "failed"].contains(variant))
            XCTAssertEqual(state.phase.isWorking, ["preparing", "refreshing"].contains(variant))
            if variant == "failed" { XCTAssertTrue(state.phase.details?.hasSuffix("Message shortened.") == true) }
            let apps = (0..<120).map { ApplicationMetadata(name: $0 == 0 ? String(repeating: "Archive 東京 ", count: 10) : "Studio \($0)", bundleId: "org.example.Studio\($0)", path: "/owned/Apps/Studio \($0).app") }
            let catalogue = ApplicationCatalogue(apps: apps, locations: ["/owned/Apps", "/owned/Unavailable", "/owned/" + String(repeating: "Archive/東京/", count: 30)], complete: variant != "partial")
            let suite = "ebb.library-layout-" + UUID().uuidString, preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { preferences.removePersistentDomain(forName: suite) }
            let store = EbbStore(appsState: InstalledAppsState(preferences: preferences)); store.engineCapabilities = ["direct-app-inspection-v1"]; store.appsState.replaceCatalogue(catalogue)
            for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                let host = NSHostingView(rootView: AppLibraryStatusPopover(catalogue: catalogue, freshness: state, chosenPaths: []).environment(\.colorScheme, scheme))
                host.frame.size = host.fittingSize
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                XCTAssertEqual(host.bounds.width, 430); XCTAssertEqual(host.bounds.height, 420)
                let scroll = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.first)
                let frame = host.convert(scroll.bounds, from: scroll)
                if let popoverFrame { XCTAssertEqual(frame, popoverFrame) } else { popoverFrame = frame }
                XCTAssertEqual(scroll.scrollerStyle, .overlay); XCTAssertEqual(scroll.verticalScroller?.controlSize, .small)
                try render(host, "app-library-status-\(variant)-\(appearance)"); window.contentView = nil
                for width in [900.0, 1112.0] {
                    let workspace = NSHostingView(rootView: InstalledAppsLibraryPane(store: store, state: store.appsState, activity: AppActivity(runningPaths: []), freshness: state, exporting: false, export: { _, _, _ in }).frame(width: width, height: 622).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                    workspace.frame = CGRect(x: 0, y: 0, width: width, height: 622)
                    let pane = NSWindow(contentRect: workspace.bounds, styleMask: [.borderless], backing: .buffered, defer: false); pane.appearance = window.appearance; pane.contentView = workspace
                    pane.layoutIfNeeded(); workspace.layoutSubtreeIfNeeded()
                    let table = try XCTUnwrap(SourcesFixture.views(workspace).compactMap { $0 as? NativeFileTableView }.first), list = try XCTUnwrap(table.enclosingScrollView)
                    let frame = workspace.convert(list.bounds, from: list), key = "\(width)-\(appearance)"
                    if let previous = frames[key] { XCTAssertEqual(frame, previous) } else { frames[key] = frame }
                    XCTAssertEqual(frame.width, 330)
                    try render(workspace, "app-library-pane-\(variant)-\(appearance)-\(Int(width))"); pane.contentView = nil
                }
            }
            XCTAssertEqual(state.phase.needsAttention, ["partial", "failed"].contains(variant))
            if variant == "refreshing" { XCTAssertEqual(state.phase, .refreshing) }
            observing.cancel(); await opening.release(); await gate.release(); await observing.value; await store.stop()
        }
    }
    private func render(_ host: NSView, _ name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_LIBRARY_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
