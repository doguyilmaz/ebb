import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppBrowserConnectionTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Studio", bundleId: "org.example.Studio", path: "/Applications/Studio.app")
    private let path = "/Users/sample/Library/Application Support/Google/Chrome/NativeMessagingHosts/different.registration.json"

    private func location(kept: Bool = false, long: Bool = false) -> ApplicationInspectionLocation {
        let program = app.path + "/Contents/MacOS/" + (long ? String(repeating: "Readable application component ", count: 12) : "browser helper")
        return .init(path: path, relation: "native-host", uncertain: kept, keptBecause: kept ? "The program is unavailable; this connection stays kept." : nil,
                     role: "data", state: kept ? "kept" : "measured", bytes: kept ? nil : 512, alloc: kept ? nil : 4096,
                     nativeHost: .init(browser: "Google Chrome", program: program))
    }

    func testBrowserRegistrationIsAnExplicitExactFileChoiceWithItsOwnGroup() throws {
        for kept in [false, true] {
            let reference = location(kept: kept)
            let report = ApplicationInspectionReport(application: app, locations: [reference], complete: true)
            let inventory = AppFileInventory(report: report)
            let group = try XCTUnwrap(inventory.roots.first)
            let node = try XCTUnwrap(group.children.first)
            XCTAssertEqual(group.title, "Browser connections")
            XCTAssertEqual(node.symbol, "link")
            XCTAssertEqual(node.detail, "Google Chrome")
            XCTAssertEqual(node.evidence.title, "Browser connection")
            XCTAssertEqual(node.evidence.target, reference.nativeHost?.program)
            XCTAssertTrue(node.evidence.selectionNote?.contains("Not selected by default") == true)
            XCTAssertTrue(node.evidence.effect?.contains("disable the browser connection") == true)
            XCTAssertEqual(inventory.removablePaths, kept ? [] : [path])
            XCTAssertTrue(inventory.initialSelection.isEmpty)
            XCTAssertTrue(inventory.resetPaths.isEmpty)
            XCTAssertTrue(inventory.ordinarySelection.isEmpty)
            XCTAssertFalse(inventory.removablePaths.contains(URL(fileURLWithPath: path).deletingLastPathComponent().path))
            if kept {
                XCTAssertEqual(AppKeptFilesPresentation(report: report, query: "Google Chrome").visible, [reference])
                XCTAssertEqual(AppKeptFilesPresentation(report: report, query: "browser helper").visible, [reference])
            }
        }
    }

    func testReferenceSurvivesDecodingButDoesNotGrantRemovalAuthority() throws {
        let kept = location(kept: true)
        let decoded = try JSONDecoder().decode(ApplicationInspectionLocation.self, from: JSONEncoder().encode(kept))
        XCTAssertEqual(decoded, kept)
        XCTAssertFalse(decoded.canSelectForRemoval)
        let older = Data(#"{"path":"/Applications/Studio.app","relation":"","shared":false,"uncertain":false,"role":"application","state":"kept"}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(ApplicationInspectionLocation.self, from: older).nativeHost)
        let legacyHost = Data(#"{"browser":"Firefox","program":"/Applications/Studio.app/Helper"}"#.utf8)
        let host = try JSONDecoder().decode(ApplicationNativeHostReference.self, from: legacyHost)
        XCTAssertNil(host.scope)
        XCTAssertNil(host.historical)
    }

    func testSystemAndHistoricalConnectionsStayKeptAndExplainTheirSource() throws {
        let program = app.path + "/Contents/MacOS/Browser Helper"
        let cases = [
            (ApplicationNativeHostReference(browser: "Microsoft Edge", program: program, scope: "system"),
             "System-wide browser connection", "All users", "Selected-app check"),
            (ApplicationNativeHostReference(browser: "Microsoft Edge Beta", program: program, historical: true),
             "Browser connection", "Earlier app", "Earlier app location")
        ]
        for (reference, title, detail, source) in cases {
            let kept = ApplicationInspectionLocation(path: path, relation: "native-host", role: "data", state: "measured",
                bytes: 512, alloc: 4096, nativeHost: reference)
            let decoded = try JSONDecoder().decode(ApplicationInspectionLocation.self, from: JSONEncoder().encode(kept))
            XCTAssertFalse(decoded.canSelectForRemoval, "Scope independently keeps the record")
            let report = ApplicationInspectionReport(application: app, locations: [decoded], complete: true)
            let inventory = AppFileInventory(report: report)
            let node = try XCTUnwrap(inventory.roots.first?.children.first)
            XCTAssertTrue(inventory.removablePaths.isEmpty)
            XCTAssertTrue(node.detail.contains(detail))
            XCTAssertEqual(node.evidence.title, title)
            XCTAssertEqual(node.evidence.source, source)
            XCTAssertEqual(node.evidence.target, program)
            XCTAssertNil(node.evidence.effect)
            XCTAssertEqual(AppKeptFilesPresentation(report: report, query: detail).visible, [decoded])

            for scheme in [ColorScheme.light, .dark] {
                let (view, window) = AppLibraryFixture.mount(
                    AppFileEvidenceView(node: node, embedded: true).environment(\.colorScheme, scheme),
                    size: CGSize(width: 450, height: 425),
                    appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                let labels = ["Kept on your Mac", title, "Configured program", source]
                let painted = try RenderedViewText.frames(in: view, labels: labels + ["If removed"])
                for label in labels { XCTAssertTrue(view.bounds.contains(try XCTUnwrap(painted[label], label))) }
                XCTAssertNil(painted["If removed"])
            }
        }
    }

    func testLongBrowserTargetFitsExistingBoundedEvidenceInspectorInBothAppearances() throws {
        for (name, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            let report = ApplicationInspectionReport(application: app, locations: [location(kept: true, long: true)], complete: true)
            let node = try XCTUnwrap(AppFileInventory(report: report).roots.first?.children.first)
            let host = NSHostingView(rootView: AppFileEvidenceView(node: node).environment(\.colorScheme, scheme))
            host.frame.size = host.fittingSize
            XCTAssertEqual(host.bounds.width, 400, accuracy: 1)
            XCTAssertLessThanOrEqual(host.bounds.height, 450)
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua)
            window.contentView = host
            defer { window.contentView = nil }
            host.layoutSubtreeIfNeeded()
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-browser-connection-\(name).png"))
            }
        }
    }
}
