import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppContainerMetadataTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Editor", bundleId: "com.example.Editor", path: "/Applications/Editor.app")
    private let path = "/Users/sample/Library/Containers/01234567-89AB-CDEF-0123-456789ABCDEF"
    private func location(kept: Bool, long: Bool = false) -> ApplicationInspectionLocation {
        .init(path: path, relation: "container-metadata", uncertain: kept, keptBecause: kept ? "Another installation may use this container; it stays kept." : nil,
              role: "data", state: kept ? "kept" : "measured", bytes: kept ? nil : 2048, alloc: kept ? nil : 4096,
              containerMetadata: .init(identifier: long ? "com.example." + String(repeating: "LongIdentifier", count: 16) : app.bundleId, metadataPath: path + "/.com.apple.containermanagerd.metadata.plist"))
    }
    func testMetadataContainerIsAnExplicitChoiceAndKeepsItsExactEvidence() throws {
        for kept in [false, true] {
            let item = location(kept: kept), report = ApplicationInspectionReport(application: app, locations: [location(kept: kept)], complete: true)
            let inventory = AppFileInventory(report: report), group = try XCTUnwrap(inventory.roots.first), node = try XCTUnwrap(group.children.first)
            XCTAssertEqual(group.title, "Containers")
            XCTAssertEqual(node.title, "App container · 01234567…CDEF")
            XCTAssertEqual(node.detail, app.bundleId)
            XCTAssertEqual(node.path, path)
            XCTAssertEqual(node.evidence.title, "Container identity match")
            XCTAssertEqual(node.evidence.targetTitle, "Identity metadata")
            XCTAssertEqual(node.evidence.identifier, app.bundleId)
            XCTAssertEqual(node.evidence.target, item.containerMetadata?.metadataPath)
            XCTAssertTrue(node.evidence.effect?.contains("documents and settings") == true)
            XCTAssertTrue(inventory.initialSelection.isEmpty)
            XCTAssertTrue(inventory.resetPaths.isEmpty)
            XCTAssertEqual(inventory.removablePaths, kept ? [] : [path])
            if kept { XCTAssertEqual(AppKeptFilesPresentation(report: report, query: app.bundleId).visible, [item]) }
        }
    }
    func testOptionalMetadataDecodesWithoutChangingEligibility() throws {
        let item = location(kept: true)
        XCTAssertEqual(try JSONDecoder().decode(ApplicationInspectionLocation.self, from: JSONEncoder().encode(item)), item)
        let older = Data(#"{"path":"/Applications/Editor.app","relation":"","shared":false,"uncertain":false,"role":"application","state":"kept"}"#.utf8)
        let decoded = try JSONDecoder().decode(ApplicationInspectionLocation.self, from: older)
        XCTAssertNil(decoded.containerMetadata); XCTAssertFalse(decoded.canSelectForRemoval)
    }
    func testContainerEvidenceFitsBothAppearancesAndLongIdentifiers() throws {
        for (name, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            for long in [false, true] {
                let report = ApplicationInspectionReport(application: app, locations: [location(kept: true, long: long)], complete: true)
                let node = try XCTUnwrap(AppFileInventory(report: report).roots.first?.children.first)
                let host = NSHostingView(rootView: AppFileEvidenceView(node: node).environment(\.colorScheme, scheme)); host.frame.size = host.fittingSize
                XCTAssertEqual(host.bounds.width, 400, accuracy: 1); XCTAssertLessThanOrEqual(host.bounds.height, 450)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; host.layoutSubtreeIfNeeded()
                let visible = try RenderedViewText.frames(in: host, labels: ["Recorded identifier", "Location"])
                XCTAssertNotNil(visible["Recorded identifier"]); XCTAssertNotNil(visible["Location"])
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-container-\(name)-\(long ? "long" : "normal").png"))
                }
            }
        }
    }
}
