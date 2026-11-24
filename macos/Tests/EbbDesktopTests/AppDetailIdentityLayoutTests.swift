import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppDetailIdentityLayoutTests: XCTestCase {
    func testNarrowProfilesKeepBothTitleLinesAboveVersionAndActions() throws {
        // Two explicit lines make the vertical layout independent of font width and OCR word wrapping.
        let name = "Archive Studio\nWorkspace Tools 東京"
        let version = "2.4.1"
        let path = "/OwnedFixture/Applications/Archive Studio.app"
        let app = InstalledApp(name: name, bundleId: "org.fixture.Archive", version: version, path: path,
                               bytes: 4096, alloc: 4096, apple: false, rootOwned: false, executable: "Archive")
        let removed = try XCTUnwrap(RemovedAppEntry(AppPresenceFixtureClient.candidate(name: name)))
        for dark in [false, true] {
            let store = EbbStore()
            let activity = AppActivity(runningPaths: [])
            let live = ApplicationMetadata(name: name, bundleId: app.bundleId, version: version, path: path)
            try check(InstalledAppDetail(store: store, activity: activity, app: app), width: 610, dark: dark, version: "Version " + version, action: "Show in Finder", label: "scanned")
            try check(LiveInstalledAppDetail(store: store, activity: activity, app: live), width: 610, dark: dark, version: "Version " + version, action: "Show in Finder", label: "live")
            try check(RemovedAppDetail(store: store, entry: removed), width: 569, dark: dark, version: "Last observed", action: "Earlier location", label: "left-behind")
        }
    }

    private func check(_ view: some View, width: CGFloat, dark: Bool, version: String, action: String, label: String) throws {
        let (host, window) = AppLibraryFixture.mount(view.background(EbbTheme.paper).environment(\.colorScheme, dark ? .dark : .light),
            size: CGSize(width: width, height: 540), appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
        defer { window.contentView = nil }
        let titleLabels = ["Archive Studio", "Workspace Tools", version, action]
        let header = CGRect(x: 0, y: host.isFlipped ? 0 : host.bounds.height - 180, width: width, height: 180)
        let raster = try RenderedViewText.frames(in: host, labels: titleLabels, region: header)
        if let output = ProcessInfo.processInfo.environment["EBB_PROFILE_RENDER_DIR"] {
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: header))
            host.cacheDisplay(in: header, to: rep)
            let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try png.write(to: URL(fileURLWithPath: output).appendingPathComponent("\(label)-\(dark ? "dark" : "light").png"))
        }
        for text in titleLabels { XCTAssertNotNil(raster[text], "\(label) is missing \(text)") }
        let bounds = titleLabels.compactMap { raster[$0] }
        guard bounds.count == titleLabels.count else { return }
        let topDown = bounds.map { rect in host.isFlipped ? rect : CGRect(x: rect.minX, y: host.bounds.height - rect.maxY, width: rect.width, height: rect.height) }
        for (first, second) in zip(topDown, topDown.dropFirst()) {
            XCTAssertLessThanOrEqual(first.maxY, second.minY + 0.5, "\(label) identity lines, version and actions must not overlap")
        }
    }
}
