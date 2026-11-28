import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppLaunchAgentEvidenceTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Studio", bundleId: "org.example.Studio", path: "/Applications/Studio.app")
    private let path = "/Users/sample/Library/LaunchAgents/old-service.plist"

    func testVerifiedConfigurationsRemainAvailableForExplicitSelection() throws {
        let agent = ApplicationLaunchAgentReference(label: "org.example.Studio.worker", target: "/Applications/Studio.app/Contents/MacOS/Agent", targetKind: "program", match: "verified")
        for item in [location(agent, kept: false), location(nil, kept: false)] {
            let inventory = AppFileInventory(report: .init(application: app, locations: [item], complete: true))
            XCTAssertEqual(inventory.removablePaths, [path])
            XCTAssertTrue(inventory.initialSelection.isEmpty)
            XCTAssertTrue(inventory.resetPaths.isEmpty)
            XCTAssertTrue(inventory.ordinarySelection.isEmpty)
        }
        let item = location(agent, kept: false)
        XCTAssertEqual(try JSONDecoder().decode(ApplicationInspectionLocation.self, from: JSONEncoder().encode(item)), item)
        let evidence = AppFileEvidence(location: item)
        XCTAssertTrue(evidence.effect?.contains("checks the registration") == true)
        XCTAssertTrue(evidence.effect?.contains("Undo restores the file") == true)
        XCTAssertNil(AppFileEvidence(location: location(agent, kept: true)).effect)
    }

    func testHistoricalTargetsAreSearchableAndVisibleInKeptDetails() throws {
        let agent = ApplicationLaunchAgentReference(label: "org.example.old.worker", target: "/Applications/Studio.app/Contents/MacOS/RecordedWorker", targetKind: "program", match: "earlier-path")
        let item = location(agent, kept: true)
        let report = ApplicationInspectionReport(application: app, locations: [item], complete: true, applicationMissing: true)
        let presentation = AppKeptFilesPresentation(report: report, query: "RecordedWorker")
        XCTAssertEqual(presentation.visible, [item])
        XCTAssertEqual(AppKeptFilesPresentation(report: report, query: "org.example.old").visible, [item])
        let inventory = AppFileInventory(report: report)
        XCTAssertTrue(inventory.removablePaths.isEmpty)
        XCTAssertEqual(AppFileFilter(query: "RecordedWorker").visiblePaths(in: inventory, selection: []), [path])
        let node = presentation.node(for: item)
        XCTAssertEqual(node.evidence.target, agent.target)
        XCTAssertEqual(node.evidence.serviceLabel, agent.label)
        XCTAssertEqual(node.evidence.targetTitle, "Configured program")

        for (name, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            let (host, window) = AppLibraryFixture.mount(AppFileEvidenceView(node: node, embedded: true).environment(\.colorScheme, scheme),
                                                         size: CGSize(width: 394, height: 432), appearance: NSAppearance(named: name == "light" ? .aqua : .darkAqua))
            defer { window.contentView = nil }
            let labels = ["Why it stays", "Service label", "Configured program", "RecordedWorker", "Location"]
            let visible = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(visible[label], label) }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("launch-agent-\(name).png"))
            }
        }
    }

    func testEarlierVerificationReadsInTheKeptWorkspaceWithoutAddingRemovalAuthority() throws {
        let agent = ApplicationLaunchAgentReference(label: "org.example.Studio.worker",
            target: "/Applications/Studio.app/Contents/MacOS/Worker", targetKind: "program",
            match: "verified-earlier", observedAt: "2026-11-18T09:42:20.874425Z")
        let measured = location(agent, kept: false)
        XCTAssertFalse(measured.canSelectForRemoval)
        let kept = location(agent, kept: true)
        XCTAssertEqual(try JSONDecoder().decode(ApplicationInspectionLocation.self, from: JSONEncoder().encode(kept)), kept)
        let report = ApplicationInspectionReport(application: app, locations: [kept], complete: true, applicationMissing: true)
        XCTAssertTrue(AppFileInventory(report: report).removablePaths.isEmpty)
        XCTAssertTrue(AppFileEvidence(location: kept).source.hasPrefix("App watch · "))

        for (name, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            let workspace = AppInspectionDetailSurface(keptReport: report, isCurrent: true, onClose: {}) {
                Text("Review selected files").frame(maxWidth: .infinity, maxHeight: .infinity)
            }.environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(workspace, size: CGSize(width: 569, height: 540),
                                                         appearance: NSAppearance(named: name == "light" ? .aqua : .darkAqua))
            defer { window.contentView = nil }
            let labels = ["App files", "Kept on your Mac", "Verified before removal", "App watch", "Review selected files"]
            let visible = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels.dropLast() { XCTAssertNotNil(visible[label], label) }
            XCTAssertNil(visible["Review selected files"])
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: directory).appendingPathComponent("historical-launch-agent-\(name).png"))
            }
        }
    }

    func testHistoricalHelperRequiresRegistrationEvidenceAndStartsUnchecked() throws {
        let bytes = Data(#"{"path":"/Users/sample/Library/LaunchAgents/worker.plist","relation":"launch-agent-reference","shared":false,"uncertain":false,"role":"data","state":"measured","bytes":4096,"alloc":4096,"launchAgent":{"label":"org.example.Studio.worker","target":"/Applications/Studio.app/Contents/MacOS/Worker","targetKind":"program","match":"verified-earlier","registration":"not-registered"}}"#.utf8)
        let item = try JSONDecoder().decode(ApplicationInspectionLocation.self, from: bytes)
        let report = ApplicationInspectionReport(application: app, locations: [item], complete: true, applicationMissing: true)
        let inventory = AppFileInventory(report: report)
        XCTAssertEqual(inventory.removablePaths, [item.path])
        XCTAssertTrue(inventory.initialSelection.isEmpty)
        XCTAssertTrue(inventory.cachePaths.isEmpty)
        let group = try XCTUnwrap(inventory.roots.first)
        XCTAssertEqual(group.title, "Background helpers")
        let node = try XCTUnwrap(group.children.first)
        XCTAssertTrue(node.evidence.effect?.contains("Undo restores the file.") == true)
        XCTAssertTrue(node.evidence.effect?.contains("registration is checked again") == true)
        XCTAssertTrue(node.evidence.selectionNote?.contains("individually") == true)
        let (host, window) = AppLibraryFixture.mount(AppFileEvidenceView(node: node, embedded: true), size: CGSize(width: 410, height: 535),
                                                     appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        let labels = ["Available for review", "If removed", "Undo restores", "service registration is checked again", "Verified before removal", "Service label"]
        let visible = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(visible[label], label) }
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: directory).appendingPathComponent("historical-launch-agent-review.png"))
        }
    }

    func testSameLabelConflictStaysKeptAndShowsTheOtherConfiguration() throws {
        let conflict = "/Users/sample/Library/LaunchAgents/different-name.plist"
        let agent = ApplicationLaunchAgentReference(label: "org.example.Studio.agent", target: "/Applications/Studio.app/Contents/MacOS/Agent",
                                                    targetKind: "program", match: "recorded", conflictPath: conflict)
        let item = ApplicationInspectionLocation(path: path, relation: "identifier", uncertain: true,
                                                keptBecause: "Another file declares the same service label.", role: "data", state: "kept", launchAgent: agent)
        let report = ApplicationInspectionReport(application: app, locations: [item], complete: true)
        let inventory = AppFileInventory(report: report)
        XCTAssertTrue(inventory.removablePaths.isEmpty)
        XCTAssertEqual(AppFileFilter(query: "different-name").visiblePaths(in: inventory, selection: []), [path])
        let result = AppKeptFilesPresentation(report: report, query: "different-name")
        XCTAssertEqual(result.visible, [item])
        let node = result.node(for: item)
        XCTAssertEqual(node.evidence.conflictingConfiguration, conflict)

        let (host, window) = AppLibraryFixture.mount(AppFileEvidenceView(node: node, embedded: true),
                                                     size: CGSize(width: 394, height: 496), appearance: NSAppearance(named: .darkAqua))
        defer { window.contentView = nil }
        let labels = ["Why it stays", "Other plist with this label", "different-name.plist"]
        let visible = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(visible[label], label) }
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("launch-agent-conflict.png"))
        }
    }

    func testProgramReferenceWithIndependentLabelExplainsWhyItStays() throws {
        let agent = ApplicationLaunchAgentReference(label: "org.example.PersonalSchedule",
            target: "/Applications/Studio.app/Contents/MacOS/RenderWorker", targetKind: "program", match: "program-path")
        XCTAssertFalse(location(agent, kept: false).canSelectForRemoval)
        let item = ApplicationInspectionLocation(path: "/Users/sample/Library/LaunchAgents/scheduled-export.plist",
            relation: "launch-agent-reference", uncertain: true, keptBecause: "The service label could not be verified for this app.",
            role: "data", state: "kept", launchAgent: agent)
        let report = ApplicationInspectionReport(application: app, locations: [item], complete: true)
        let presentation = AppKeptFilesPresentation(report: report, query: "RenderWorker")
        XCTAssertEqual(presentation.visible, [item])
        let node = presentation.node(for: item)
        XCTAssertNil(node.evidence.effect)
        XCTAssertNil(node.evidence.selectionNote)
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let (host, window) = AppLibraryFixture.mount(AppFileEvidenceView(node: node, embedded: true),
                size: CGSize(width: 414, height: 478), appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let labels = ["Why it stays", "Service label", "Configured program", "RenderWorker", "program inside this app"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(frames[label], label) }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let file = URL(fileURLWithPath: directory).appendingPathComponent("launch-agent-program-\(appearance.rawValue).png")
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: file)
            }
        }
    }

    func testSharedConfigurationReadsAsAppEvidenceAndStaysKept() throws {
        let data = Data(#"{"path":"/Library/LaunchAgents/another-name.plist","relation":"launch-agent-reference","shared":true,"uncertain":true,"keptBecause":"This LaunchAgent is configured for all users. Its plist stays kept.","role":"data","state":"kept","launchAgent":{"label":"org.example.shared","target":"/Applications/Studio.app/Contents/MacOS/Agent","targetKind":"program","match":"recorded","scope":"shared"}}"#.utf8)
        let item = try JSONDecoder().decode(ApplicationInspectionLocation.self, from: data)
        let report = ApplicationInspectionReport(application: app, locations: [item], complete: true)
        let inventory = AppFileInventory(report: report)
        let group = try XCTUnwrap(inventory.roots.first)
        let node = try XCTUnwrap(group.children.first)
        XCTAssertEqual(group.title, "Background helpers")
        XCTAssertEqual(node.detail, "org.example.shared · All users")
        XCTAssertEqual(node.evidence.title, "LaunchAgent for all users")
        XCTAssertTrue(inventory.removablePaths.isEmpty)
        XCTAssertEqual(AppKeptFilesPresentation(report: report, query: "All users").visible, [item])

        let (host, window) = AppLibraryFixture.mount(AppFileEvidenceView(node: node, embedded: true),
                                                     size: CGSize(width: 414, height: 464), appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        let labels = ["LaunchAgent for all users", "Service label", "Configured program", "another-name.plist"]
        let visible = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(visible[label], label) }
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("launch-agent-shared.png"))
        }
    }

    func testSystemDaemonShowsHistoricalRelationshipAndStaysKept() throws {
        let data = Data(#"{"path":"/Library/LaunchDaemons/vendor-worker.plist","relation":"launch-daemon-reference","shared":true,"uncertain":true,"keptBecause":"This plist configures a system service. It stays outside app removal.","role":"data","state":"kept","launchAgent":{"label":"org.fixture.worker","target":"/Applications/Studio.app/Contents/MacOS/Worker","targetKind":"program","match":"earlier-path","scope":"system"}}"#.utf8)
        let item = try JSONDecoder().decode(ApplicationInspectionLocation.self, from: data)
        let report = ApplicationInspectionReport(application: app, locations: [item], complete: true)
        let inventory = AppFileInventory(report: report)
        let group = try XCTUnwrap(inventory.roots.first)
        let node = try XCTUnwrap(group.children.first)
        XCTAssertEqual(group.title, "Background helpers")
        XCTAssertEqual(node.detail, "org.fixture.worker · System service")
        XCTAssertEqual(node.evidence.title, "System LaunchDaemon")
        XCTAssertTrue(node.evidence.explanation.contains("earlier location"))
        XCTAssertNil(node.evidence.effect)
        XCTAssertNil(node.evidence.selectionNote)
        XCTAssertTrue(inventory.removablePaths.isEmpty)
        XCTAssertEqual(AppKeptFilesPresentation(report: report, query: "System service").visible, [item])

        let (host, window) = AppLibraryFixture.mount(AppFileEvidenceView(node: node, embedded: true),
                                                     size: CGSize(width: 414, height: 464), appearance: NSAppearance(named: .aqua))
        defer { window.contentView = nil }
        let labels = ["System LaunchDaemon", "earlier location", "Service label", "Configured program", "vendor-worker.plist"]
        let visible = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(visible[label], label) }
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("launch-daemon-kept.png"))
        }
    }

    private func location(_ agent: ApplicationLaunchAgentReference?, kept: Bool) -> ApplicationInspectionLocation {
        .init(path: path, relation: "identifier", uncertain: kept, keptBecause: kept ? "The current owner and service registration are unverified." : nil,
              role: "data", state: kept ? "kept" : "measured", bytes: kept ? nil : 50, alloc: kept ? nil : 4096, launchAgent: agent)
    }
}
