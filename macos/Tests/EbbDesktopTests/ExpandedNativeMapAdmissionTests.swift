import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class ExpandedNativeMapAdmissionTests: XCTestCase {
    func testTheRetainedMapBehindAnExpandedPaneCannotRunItsOldAccessibilityAction() async throws {
        await DesktopTransport.shared.reset()
        let suite = "ebb.map-admission." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite)); defaults.set(ExplorerMode.sunburst.rawValue, forKey: "explore.mode")
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = try OverviewFixture.store(); store.path = "/SampleDisk"; store.slice = store.overviewSlice; store.section = .explore
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [DesktopURLProtocol.self]
        store.connection = .ready(try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "owned-fixture", session: URLSession(configuration: configuration)))
        let host = NSHostingView(rootView: EbbWorkspaceView(store: store).frame(width: 1200, height: 740).defaultAppStorage(defaults))
        host.frame.size = CGSize(width: 1200, height: 740)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.contentView = host
        defer { window.contentView = nil }; host.layoutSubtreeIfNeeded()
        let map = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
        let action = try XCTUnwrap((map.accessibilityChildren() ?? []).compactMap { $0 as? DiskMapAccessibilityElement }.first)
        store.expandedChart = .explorer; host.layoutSubtreeIfNeeded()
        var opened: [String] = []; map.open = { opened.append($0) }
        XCTAssertFalse(map.isInteractive)
        _ = action.accessibilityPerformPress()
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        XCTAssertTrue(opened.isEmpty)
        store.expandedChart = nil; host.layoutSubtreeIfNeeded()
        XCTAssertTrue(map.isInteractive)
        map.open = { opened.append($0) }
        let fresh = try XCTUnwrap((map.accessibilityChildren() ?? []).compactMap { $0 as? DiskMapAccessibilityElement }.first)
        XCTAssertFalse(fresh === action)
        _ = fresh.accessibilityPerformPress()
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        XCTAssertEqual(opened.count, 1)
    }
}
