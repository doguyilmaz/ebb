import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PreferencesNavigationTests: XCTestCase {
    func testCategoryChangesKeepDraftAndDoNotRestartTheMountedServiceReader() async throws {
        let suite = "ebb.preferences-navigation.\(UUID())", preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let store = EbbStore()
        store.settings = Settings(root: "/owned/original", threads: 0, staleDays: 90, largeFile: "1GB", protect: ["~/Documents/**"], backgroundScans: true, lowSpaceGb: 20)
        store.preferencesState.accept(try XCTUnwrap(store.settings))
        let loaded = expectation(description: "Only the first Connections visit reads service status")
        let repeated = expectation(description: "Returning to Connections retains its native owner"); repeated.isInverted = true
        var reads = 0
        let base = ServiceReviewFixture.service("running")
        let service = ServiceSettingsService(status: {
            reads += 1
            if reads == 1 { loaded.fulfill() } else { repeated.fulfill() }
            return ServiceReviewFixture.daemon("running")
        }, latest: base.latest, read: base.read, pid: base.pid, review: base.review, start: base.start, wait: base.wait, now: base.now)
        store.serviceSettings = service
        let (host, window) = AppLibraryFixture.mount(PreferencesView(store: store).defaultAppStorage(preferences))
        defer { window.contentView = nil }
        let picker = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSegmentedControl }.first { $0.segmentCount == 4 })
        let action = try XCTUnwrap(picker.action)
        store.preferencesState.root = "/owned/unsaved"; store.preferencesState.addProtection("~/Projects/**")
        let draft = store.preferencesState.draft
        picker.selectedSegment = 3; XCTAssertTrue(NSApp.sendAction(action, to: picker.target, from: picker)); host.layoutSubtreeIfNeeded()
        await fulfillment(of: [loaded], timeout: 2)
        let visibility = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? RetainedScrollVisibilityView }.first)
        let retainedScroll = try XCTUnwrap(visibility.enclosingScrollView)
        for segment in [1, 2, 0, 3] {
            picker.selectedSegment = segment; XCTAssertTrue(NSApp.sendAction(action, to: picker.target, from: picker)); host.layoutSubtreeIfNeeded()
            XCTAssertEqual(store.preferencesState.draft, draft); XCTAssertTrue(store.preferencesState.dirty)
            XCTAssertEqual(retainedScroll.isHidden, segment != 3)
            XCTAssertEqual(retainedScroll.isAccessibilityHidden(), segment != 3)
            XCTAssertTrue(visibility.enclosingScrollView === retainedScroll)
        }
        await fulfillment(of: [repeated], timeout: 0.15)
        XCTAssertEqual(reads, 1)

        window.contentView = nil
        let (reopenedHost, reopenedWindow) = AppLibraryFixture.mount(
            PreferencesView(store: store, service: base).defaultAppStorage(preferences)
        )
        defer { reopenedWindow.contentView = nil }
        let reopenedPicker = try XCTUnwrap(AppLibraryFixture.views(reopenedHost).compactMap { $0 as? NSSegmentedControl }.first { $0.segmentCount == 4 })
        XCTAssertEqual(reopenedPicker.selectedSegment, 3, "Reopening Settings starts in the last category")
        XCTAssertEqual(store.preferencesState.draft, draft)
        await store.stop()
    }
}
