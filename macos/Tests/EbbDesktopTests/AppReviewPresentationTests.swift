import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppReviewPresentationTests: XCTestCase {
    private let container = "/SampleDisk/Library/Containers/01234567-89AB-CDEF-0123-456789ABCDEF"

    func testLegacyReviewsKeepTheirExactFilenameWithoutInferringARelationship() throws {
        let data = Data(#"{"path":"/Library/Containers/01234567-89AB-CDEF-0123-456789ABCDEF","bytes":128,"safety":"caution","action":{"kind":"trash"}}"#.utf8)
        let item = try JSONDecoder().decode(PlanItem.self, from: data)
        XCTAssertNil(item.appContext)
        XCTAssertEqual(PlanItemPresentation(item: item).title, "01234567-89AB-CDEF-0123-456789ABCDEF")
        XCTAssertNil(PlanItemPresentation(item: item).relationship)
        XCTAssertEqual(PlanItemPresentation(item: item).detailFields.map(\.0), ["Location"])
    }

    func testRecordedContextRoundTripsAndKeepsExactTargetsAccessible() throws {
        let context = AppReviewContext(name: "Harbor", role: "data", relation: "container-metadata", identifier: "org.fixture.Harbor")
        let item = PlanItem(path: container, safety: "caution", action: .init(kind: "trash"), appContext: context)
        let decoded = try JSONDecoder().decode(PlanItem.self, from: JSONEncoder().encode(item))
        XCTAssertEqual(decoded, item)
        let presentation = PlanItemPresentation(item: decoded)
        XCTAssertEqual(presentation.title, "App container · 01234567…CDEF")
        XCTAssertEqual(presentation.relationship, "Documents and settings")
        XCTAssertEqual(presentation.detailFields.map(\.1), [container, "Harbor", "org.fixture.Harbor"])
        let future = PlanItem(path: container, safety: "caution", action: .init(kind: "trash"), appContext: .init(name: "Harbor", role: "data", relation: "future-rule"))
        XCTAssertEqual(PlanItemPresentation(item: future).title, "01234567-89AB-CDEF-0123-456789ABCDEF")
        XCTAssertNil(PlanItemPresentation(item: future).relationship)
    }

    func testBrowserReviewNamesTheConnectionAndPreservesItsProgram() {
        let program = "/Applications/Harbor.app/Contents/MacOS/Host"
        let item = PlanItem(path: "/Library/NativeMessagingHosts/connection.json", safety: "caution", action: .init(kind: "trash"), appContext: .init(name: "Harbor", role: "data", relation: "native-host", browser: "Google Chrome", program: program))
        let presentation = PlanItemPresentation(item: item)
        XCTAssertEqual(presentation.title, "connection.json")
        XCTAssertEqual(presentation.relationship, "Google Chrome connection")
        XCTAssertEqual(presentation.detailFields.map(\.1), [item.path, "Harbor", program])
    }

    func testBackgroundHelperReviewShowsItsIdentityAndFileOnlyRecovery() throws {
        let app = "/Applications/Harbor Studio.app"
        let program = app + "/Contents/MacOS/Sync Worker"
        let path = "/SampleDisk/Library/LaunchAgents/worker.plist"
        let label = "org.fixture.Harbor.Sync"
        let context = AppReviewContext(name: "Harbor Studio", role: "data", relation: "identifier",
                                       program: program, serviceLabel: label)
        let warnings = [
            "Stops the matching service if registered. Undo restores only the file.",
            "This file moves to Trash only if the service is still unregistered."
        ]
        let legacy = Data(#"{"name":"Harbor Studio","role":"data","relation":"identifier"}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(AppReviewContext.self, from: legacy).serviceLabel)
        for (index, warning) in warnings.enumerated() {
            let installed = index == 0
            let item = PlanItem(path: path, bytes: 4096, safety: "caution", action: .init(kind: "trash", unload: installed),
                                warnings: [warning], appContext: context)
            let decoded = try JSONDecoder().decode(PlanItem.self, from: JSONEncoder().encode(item))
            let presentation = PlanItemPresentation(item: decoded)
            XCTAssertEqual(decoded, item)
            XCTAssertEqual(presentation.title, "worker.plist")
            XCTAssertEqual(presentation.relationship, "Background helper")
            XCTAssertEqual(presentation.actionEffect, installed ? "Restores the file only" : "Uses space in Trash")
            XCTAssertEqual(presentation.detailFields.map(\.1), [path, "Harbor Studio", label, program, warning])
            let scope = AppReviewScope(name: "Harbor Studio", path: app, applicationMissing: !installed, complete: true)
            let plan = Plan(id: "fixture", created: "2026-11-28T00:00:00Z", expires: "2100-01-01T00:00:00Z",
                            source: "native-app-reset", items: [item], bytes: 4096, needsApproval: true, appReview: scope)
            for scheme in [ColorScheme.light, .dark] {
                let dark = scheme == .dark
                let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                let suffix = "\(installed ? "installed" : "earlier")-\(dark ? "dark" : "light")"
                let review = PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme)
                let (host, window) = AppLibraryFixture.mount(review, size: CGSize(width: 820, height: 522), appearance: appearance)
                defer { window.contentView = nil }
                let headline = installed ? "The app stays installed" : "Earlier installation"
                let condition = installed ? ["Stops the matching service", "Undo restores only the file"] : ["service is still unregistered"]
                let labels = [headline, "Background helper", "worker.plist", "Move to Trash"] + condition
                let visible = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels { XCTAssertNotNil(visible[label], "\(suffix): \(label)") }
                let list = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
                XCTAssertLessThanOrEqual(try XCTUnwrap(list.documentView).bounds.height, list.contentView.bounds.height + 1, suffix)
                try captureHelperReview(host, name: "helper-review-\(suffix)")

                let (details, detailWindow) = AppLibraryFixture.mount(PlanItemDetails(item: decoded) {}
                    .buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme), size: CGSize(width: 820, height: 365), appearance: appearance)
                defer { detailWindow.contentView = nil }
                let evidence = ["Service label", "Configured program", "Sync Worker", "Back to items"]
                let fields = try RenderedViewText.frames(in: details, labels: evidence)
                for label in evidence { XCTAssertNotNil(fields[label], "\(suffix): \(label)") }
                try captureHelperReview(details, name: "helper-evidence-\(suffix)")
            }
        }
    }

    private func captureHelperReview(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_HELPER_REVIEW_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let file = URL(fileURLWithPath: directory).appendingPathComponent(name + ".png")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: file)
    }

    func testSourceLabelCannotClaimThatTheAppStaysWhenItemContextDisagrees() {
        func item(_ context: AppReviewContext?) -> PlanItem {
            PlanItem(path: "/SampleDisk/selected", safety: "caution", action: .init(kind: "trash"), appContext: context)
        }
        func plan(_ items: [PlanItem], source: String = "native-app-reset") -> Plan {
            Plan(id: "fixture", created: "", expires: "", source: source, items: items)
        }
        let data = item(.init(name: "Harbor", role: "data"))
        XCTAssertEqual(plan([data]).retainedApplicationName, "Harbor")
        XCTAssertNil(plan([]).retainedApplicationName)
        XCTAssertNil(plan([data, item(nil)]).retainedApplicationName)
        XCTAssertNil(plan([data, item(.init(name: "Harbor", role: "application"))]).retainedApplicationName)
        XCTAssertNil(plan([data, item(.init(name: "Other", role: "data"))]).retainedApplicationName)
        XCTAssertNil(plan([data], source: "native-apps").retainedApplicationName)
    }

    func testLongReviewRowsAndDetailsStayBoundedInBothAppearances() throws {
        for scheme in [ColorScheme.light, .dark] {
            for relation in ["native-host", "container-metadata"] {
                let name = String(repeating: "Harbor 東京 — workspace ", count: 16)
                let context = AppReviewContext(name: name, role: "data", relation: relation, identifier: String(repeating: "org.fixture.", count: 30), browser: "Google Chrome", program: "/Applications/" + name + ".app/Contents/MacOS/Host")
                let item = PlanItem(path: relation == "container-metadata" ? container : "/SampleDisk/Library/NativeMessagingHosts/" + name + ".json", bytes: 128, safety: "caution", action: .init(kind: "trash"), appContext: context)
                let row = NSHostingView(rootView: PlanReviewItemRow(item: item, showsSafety: false) { Button("Details") {} }
                    .frame(width: 772).environment(\.colorScheme, scheme))
                XCTAssertLessThanOrEqual(row.fittingSize.height, 140)
                let details = NSHostingView(rootView: PlanItemDetails(item: item) {}
                    .frame(width: 520, height: 300).environment(\.colorScheme, scheme))
                details.frame.size = details.fittingSize
                XCTAssertEqual(details.bounds.width, 520, accuracy: 1)
                XCTAssertEqual(details.bounds.height, 300, accuracy: 1)
                let window = NSWindow(contentRect: details.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.contentView = details
                window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                defer { window.contentView = nil }
                details.layoutSubtreeIfNeeded()
                let scroll = try XCTUnwrap(AppLibraryFixture.views(details).compactMap { $0 as? NSScrollView }.first)
                let document = try XCTUnwrap(scroll.documentView)
                XCTAssertGreaterThan(document.bounds.height, scroll.contentView.bounds.height)
                XCTAssertLessThanOrEqual(scroll.contentView.bounds.height, 270)
                document.scroll(NSPoint(x: 0, y: document.bounds.height))
                XCTAssertEqual(scroll.documentVisibleRect.maxY, document.bounds.maxY, accuracy: 1)
                let bitmap = try XCTUnwrap(details.bitmapImageRepForCachingDisplay(in: details.bounds))
                details.cacheDisplay(in: details.bounds, to: bitmap)
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-review-\(relation)-\(scheme == .dark ? "dark" : "light").png"))
                }
            }
        }
    }

    func testShortDetailsShowTheExactTargetAndRecoveryWithTheSameViewport() throws {
        let items = [
            PlanItem(path: "/SampleDisk/short.txt", safety: "caution", action: .init(kind: "trash")),
            PlanItem(path: container, safety: "caution", action: .init(kind: "trash"), appContext: .init(name: "Harbor Studio", role: "data", relation: "container-metadata", identifier: "org.fixture.Harbor")),
        ]
        for scheme in [ColorScheme.light, .dark] {
            var viewportHeights: [CGFloat] = []
            for (index, item) in items.enumerated() {
                let host = NSHostingView(rootView: PlanItemDetails(item: item) {}
                    .frame(width: 700, height: 330).environment(\.colorScheme, scheme))
                host.frame.size = host.fittingSize
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.contentView = host
                window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                defer { window.contentView = nil }
                host.layoutSubtreeIfNeeded()
                let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
                let document = try XCTUnwrap(scroll.documentView)
                XCTAssertLessThanOrEqual(document.bounds.height, scroll.contentView.bounds.height + 1)
                viewportHeights.append(scroll.contentView.bounds.height)
                let labels = ["Back to items", "Copy location", "Uses space in Trash", item.path]
                let visible = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels { XCTAssertNotNil(visible[label], label) }
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-review-short-\(index)-\(scheme == .dark ? "dark" : "light").png"))
                }
            }
            XCTAssertEqual(viewportHeights[0], viewportHeights[1], accuracy: 1)
        }
    }

    func testTwoAssociationReviewFitsWithoutAnUnnecessaryListScroll() throws {
        let items = [
            PlanItem(path: container, bytes: 8192, safety: "caution", action: .init(kind: "trash"), appContext: .init(name: "Harbor Studio", role: "data", relation: "container-metadata", identifier: "org.fixture.Harbor")),
            PlanItem(path: "/SampleDisk/Library/Application Support/Google/Chrome/NativeMessagingHosts/connection.json", bytes: 4096, safety: "caution", action: .init(kind: "trash"), appContext: .init(name: "Harbor Studio", role: "data", relation: "native-host", browser: "Google Chrome", program: "/Applications/Harbor Studio.app/Contents/MacOS/Host")),
        ]
        let plan = Plan(id: "fixture", created: "2026-11-17T00:00:00Z", expires: "2100-01-01T00:00:00Z", source: "native-app-reset", items: items, bytes: 12288, needsApproval: true)
        for scheme in [ColorScheme.light, .dark] {
            let host = NSHostingView(rootView: PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme))
            host.frame.size = host.fittingSize
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            window.contentView = host
            defer { window.contentView = nil }
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(host.bounds.width, 820, accuracy: 1)
            XCTAssertEqual(host.bounds.height, 560, accuracy: 1)
            let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            XCTAssertLessThanOrEqual(try XCTUnwrap(scroll.documentView).bounds.height, scroll.contentView.bounds.height + 1)
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-review-sheet-\(scheme == .dark ? "dark" : "light").png"))
            }
        }
    }

    func testAppReviewDistinguishesTheSelectedCopyWithoutRelatedFiles() throws {
        let name = "Northwind Studio"
        let selected = "/SampleDisk/Applications/\(name).app"
        let installations = [
            ApplicationRelatedMatch(name: name, path: "/SampleDisk/Archives/\(name).app",
                                    bundleId: "org.example.northwind", kind: "same-identifier"),
            ApplicationRelatedMatch(name: "Northwind Studio 音声編集・制作 – Extended Production Workspace and Recording Suite",
                                    path: "/SampleDisk/Studio Recordings and Media Production/Backup Applications/Northwind Studio.app",
                                    bundleId: "org.example.northwind", kind: "same-identifier")
        ]
        let item = PlanItem(path: selected, bytes: 4096, safety: "caution", action: .init(kind: "trash"))
        for scheme in [ColorScheme.light, .dark] {
            let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            let size = CGSize(width: 820, height: 502)
            var baseline: CGFloat?
            for matches in [[ApplicationRelatedMatch](), installations] {
                let scope = AppReviewScope(name: name, path: selected, applicationMissing: false,
                                           complete: true, otherInstallations: matches)
                let plan = Plan(id: "copies", created: "", expires: "2100-01-01T00:00:00Z", source: "native-apps",
                                items: [item], bytes: item.bytes, needsApproval: true, appReview: scope)
                let (host, window) = AppLibraryFixture.mount(
                    PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme),
                    size: size, appearance: appearance)
                defer { window.contentView = nil }
                try recordReview(host, name: matches.isEmpty ? "single-installation" : "multiple-installations", scheme: scheme)
                let outcome = matches.isEmpty ? "The app moves to Trash" : "This copy moves to Trash"
                let labels = try RenderedViewText.frames(in: host,
                    labels: [outcome, "Other installs", "Move 1 item to Trash"])
                XCTAssertNotNil(labels[outcome])
                let confirm = try XCTUnwrap(labels["Move 1 item to Trash"])
                if let baseline { XCTAssertEqual(confirm.midY, baseline, accuracy: 1) }
                else { baseline = confirm.midY }
                if matches.isEmpty {
                    XCTAssertNil(labels["Other installs"])
                } else {
                    let other = try XCTUnwrap(labels["Other installs"])
                    let header = CGRect(x: 24, y: host.isFlipped ? 58 : size.height - 124, width: 772, height: 66)
                    let pathLabel = "SampleDisk/Applications"
                    let headerLabels = try RenderedViewText.frames(in: host, labels: [pathLabel], region: header)
                    let path = try XCTUnwrap(headerLabels[pathLabel], "\(scheme) selected app location")
                    XCTAssertLessThan(path.maxX, other.minX)
                    // OCR returns glyph bounds for labels with different descenders. Both must sit on the same row.
                    XCTAssertTrue(path.minY...path.maxY ~= other.midY)
                    XCTAssertTrue(other.minY...other.maxY ~= path.midY)
                }
            }
            let (host, window) = AppLibraryFixture.mount(
                AppOtherInstallationsContent(installations: installations).environment(\.colorScheme, scheme),
                size: CGSize(width: 390, height: 213), appearance: appearance)
            defer { window.contentView = nil }
            let labels = ["Other installations", "outside this review", "/SampleDisk/Archives/", "/SampleDisk/Studio Recordings"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(frames[label], "\(scheme) \(label)") }
            try recordReview(host, name: "other-installations", scheme: scheme)

            let app = ApplicationMetadata(name: name, bundleId: "org.example.northwind", path: selected)
            let report = ApplicationInspectionReport(application: app, locations: [], complete: true, otherInstallations: installations)
            let (details, detailsWindow) = AppLibraryFixture.mount(
                ApplicationIdentityDetails(observation: .previous(report), isDemo: true).environment(\.colorScheme, scheme),
                size: CGSize(width: 450, height: 390), appearance: appearance)
            defer { detailsWindow.contentView = nil }
            let detailsLabels = ["Earlier check", "Other installations", "/SampleDisk/Archives/"]
            let detailsFrames = try RenderedViewText.frames(in: details, labels: detailsLabels)
            for label in detailsLabels { XCTAssertNotNil(detailsFrames[label], "\(scheme) \(label)") }
        }
    }

    func testAppReviewShowsItsOutcomeAndOutsideLocationsInBothAppearances() throws {
        let name = "Northwind Studio 編集・記録 " + String(repeating: "Extended Production Workspace ", count: 7)
        let app = "/SampleDisk/Apps/Harbor Studio.app"
        let kept = AppReviewLocation(path: "/SampleDisk/Library/Groups/Studio Shared", reason: "Shared with another app.")
        let data = PlanItem(path: container, bytes: 8192, safety: "caution", action: .init(kind: "trash"),
                            appContext: .init(name: name, role: "data", relation: "container-metadata"))
        let bundle = PlanItem(path: app, bytes: 4096, safety: "caution", action: .init(kind: "trash"))
        let protected = PlanItem(path: app, safety: "caution", action: .init(kind: "trash"), blocked: "This app is protected.")
        let manual = PlanItem(path: app, safety: "caution", action: .init(kind: "manual", hint: "macOS requires authorization."))
        for scheme in [ColorScheme.light, .dark] {
            for (item, outcome, missing) in [(data, "The app stays installed", false), (bundle, "The app moves to Trash", false),
                                              (protected, "removal blocked", false), (manual, "Finder removal required", false),
                                              (data, "Earlier installation", true)] {
                let scope = AppReviewScope(name: name, path: app, applicationMissing: missing, complete: false, outside: [kept])
                let size = CGSize(width: 820, height: 502)
                let plan = Plan(id: "scoped", created: "", expires: "2100-01-01T00:00:00Z", source: "native-apps",
                                items: [item], bytes: item.bytes, needsApproval: true, appReview: scope)
                let view = PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme)
                let (host, window) = AppLibraryFixture.mount(view, size: size,
                    appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                var labels = [outcome, "Partial check", "Review items", "Outside this review", "File and location"]
                if item == manual { labels += ["Manual action", "The app stays installed.", "Show app in Finder", "Close"] }
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels { XCTAssertNotNil(frames[label], label) }
                if item == manual {
                    let inactive = ["I reviewed these items", "No actions to run", "Handle in its app"]
                    XCTAssertTrue(try RenderedViewText.frames(in: host, labels: inactive).isEmpty)
                }
                if missing {
                    XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["Review files left behind"]).values.first)
                }
                let outside = try XCTUnwrap(frames["Outside this review"])
                XCTAssertLessThan(outside.maxX, size.width - 20)
                let decision = try XCTUnwrap(frames[outcome])
                XCTAssertTrue(host.isFlipped ? decision.maxY < outside.minY : decision.minY > outside.maxY)
                let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
                XCTAssertLessThanOrEqual(try XCTUnwrap(scroll.documentView).bounds.height, scroll.contentView.bounds.height + 1)
                if (item == data && !missing || item == manual), let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory)
                        .appendingPathComponent("app-review-\(item == manual ? "manual" : "outside")-\(scheme == .dark ? "dark" : "light").png"))
                }
            }
        }

        let panel = PlanKeptLocationsView(appLocations: [kept], onClose: {})
        let (host, window) = AppLibraryFixture.mount(panel, size: CGSize(width: 820, height: 270))
        defer { window.contentView = nil }
        let labels = ["Back to items", "Outside this review", "Copy location", kept.path, kept.reason]
        let frames = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(frames[label], label) }
    }

    func testAppReviewNamesTheExactInstallationBeforeConfirmingDataOnly() throws {
        let name = "Harbor Studio"
        let active = "/Applications/Harbor Studio.app"
        let archive = "/Volumes/Studio Archive/Apps/Harbor Studio.app"
        let protection = AppReviewLocation(path: "/Users/studio/Library/Group Containers/Harbor",
                                           reason: "Shared with another app.", disposition: "kept")
        let item = PlanItem(path: container, bytes: 8192, safety: "caution", action: .init(kind: "trash"),
                            appContext: .init(name: name, role: "data", relation: "container-metadata"))
        for scheme in [ColorScheme.light, .dark] {
            for (index, path) in [active, archive].enumerated() {
                let scope = AppReviewScope(name: name, path: path, applicationMissing: false, complete: false, outside: [protection])
                let plan = Plan(id: "exact-installation", created: "", expires: "2100-01-01T00:00:00Z",
                                source: "native-app-reset", items: [item], bytes: item.bytes, appReview: scope)
                let view = PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme)
                let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 820, height: 502),
                    appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                try recordReview(host, name: "app-installation-\(index)", scheme: scheme)
                // Vision may merge the leading slash with the next glyph. Match the distinctive location in the rendered header.
                let location = index == 0 ? String(active.dropFirst()) : "Studio Archive/Apps/Harbor Studio.app"
                let labels = [name, location, "The app stays installed", "Partial check", "Review items", "Outside this review"]
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels { XCTAssertNotNil(frames[label], label) }
                if let pathFrame = frames[location], let tabs = frames["Review items"] {
                    XCTAssertTrue(host.bounds.contains(pathFrame))
                    XCTAssertLessThan(pathFrame.maxX, tabs.minX)
                }
                XCTAssertNil(try RenderedViewText.frames(in: host, labels: [index == 0 ? "Studio Archive/Apps/Harbor Studio.app" : active]).values.first)
            }
        }
    }

    func testAppReviewSwitchesListsInPlaceAndKeepsConfirmationWithTheProposedItems() async throws {
        let app = "/SampleDisk/Applications/Harbor Studio.app"
        let protected = AppReviewLocation(path: "/SampleDisk/Library/Groups/Harbor Shared", reason: "Used by Harbor Archive.", disposition: "kept")
        let skipped = AppReviewLocation(path: "/SampleDisk/Library/Preferences/Harbor Settings.plist", reason: "Left unchecked when review was prepared.", disposition: "unselected")
        let scope = AppReviewScope(name: "Harbor Studio", path: app, applicationMissing: false, complete: true, outside: [protected, skipped])
        let bundle = PlanItem(path: app, bytes: 4096, safety: "caution", action: .init(kind: "trash"))
        let items = [bundle] + (1...16).map {
            PlanItem(path: "/SampleDisk/Studio Footage/Clip-\($0).mov", bytes: 4096, safety: "caution", action: .init(kind: "trash"))
        }
        let plan = Plan(id: "app-review-scope", created: "", expires: "2100-01-01T00:00:00Z", source: "native-apps",
                        items: items, bytes: 69632, needsApproval: false, appReview: scope)
        for scheme in [ColorScheme.light, .dark] {
            let token = "app-review-scope-\(UUID())"
            await ReviewFixtureTransport.shared.register(token, reviews: [PendingReview(plan: plan, state: "review")],
                                                         execution: PlanResult(planId: plan.id, done: items.count))
            addTeardownBlock { await ReviewFixtureTransport.shared.unregister(token) }
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [ReviewURLProtocol.self]
            let session = URLSession(configuration: config)
            defer { session.invalidateAndCancel() }
            let store = EbbStore()
            store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session))
            let (host, window) = AppLibraryFixture.mount(
                PlanReviewView(store: store, plan: plan, approveOnly: false).environment(\.colorScheme, scheme),
                size: CGSize(width: 820, height: 640), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let stableLabels = ["Review the removal", "The app moves to Trash", "Cancel", "Move 17 items to Trash"]
            let before = try RenderedViewText.frames(in: host, labels: stableLabels)
            XCTAssertEqual(before.count, stableLabels.count)
            let identityRegion = CGRect(x: 24, y: host.isFlipped ? 18 : host.bounds.height - 121, width: 420, height: 103)
            let identity = try RenderedViewPixels.bytes(in: host, region: identityRegion)

            try sendKey("2", code: 19, modifiers: .command, window: window)
            try await Task.sleep(for: .milliseconds(20))
            host.layoutSubtreeIfNeeded()
            let protectedLabels = ["Locations and reasons", protected.reason, skipped.reason, "Kept by ebb", "Not selected"]
            let outside = try RenderedViewText.frames(in: host, labels: stableLabels + protectedLabels + ["File and location"])
            for label in protectedLabels { XCTAssertNotNil(outside[label], label) }
            XCTAssertNil(outside["File and location"])
            XCTAssertEqual(try RenderedViewPixels.bytes(in: host, region: identityRegion), identity)
            for label in stableLabels {
                XCTAssertEqual(try XCTUnwrap(before[label]).midY, try XCTUnwrap(outside[label]).midY, accuracy: 2.5, label)
            }
            try sendKey("\r", code: 36, window: window)
            try await Task.sleep(for: .milliseconds(20))
            let writes = await ReviewFixtureTransport.shared.writes(token)
            XCTAssertTrue(writes.isEmpty, "Return must not approve or execute from the excluded locations")

            let outsideField = try searchField("Find locations or evidence", in: host)
            try search("Harbor Archive", using: outsideField)
            try sendKey("\u{1b}", code: 53, window: window)
            try await Task.sleep(for: .milliseconds(20))
            host.layoutSubtreeIfNeeded()
            XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["File and location"])["File and location"])
            let find = try searchField("Find a file or location", in: host)
            let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first { view in
                !view.isHiddenOrHasHiddenAncestor && (view.documentView?.bounds.height ?? 0) > view.contentView.bounds.height + 32
            })
            scroll.contentView.scroll(to: CGPoint(x: 0, y: 108))
            scroll.reflectScrolledClipView(scroll.contentView)
            XCTAssertGreaterThan(scroll.documentVisibleRect.minY, 60)
            try search("Studio Footage", using: find)
            host.layoutSubtreeIfNeeded()
            XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["16 shown"])["16 shown"])
            XCTAssertEqual(scroll.documentVisibleRect.minY, 0, accuracy: 1, "The first filtered frame starts at the first match")
            scroll.contentView.scroll(to: CGPoint(x: 0, y: 54))
            scroll.reflectScrolledClipView(scroll.contentView)
            try await Task.sleep(for: .milliseconds(20))
            XCTAssertGreaterThan(scroll.documentVisibleRect.minY, 20)
            let viewport = host.convert(scroll.bounds, from: scroll)
            let rowLabels = ["Clip-2.mov", "Clip-3.mov", "Clip-4.mov"]
            let beforeRows = try RenderedViewText.frames(in: host, labels: rowLabels, region: viewport)
            XCTAssertEqual(beforeRows.count, rowLabels.count)
            try recordReview(host, name: "app-review-before", scheme: scheme)
            try sendKey("2", code: 19, modifiers: .command, window: window)
            try await Task.sleep(for: .milliseconds(20))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(try searchField("Find locations or evidence", in: host).stringValue, "Harbor Archive")
            XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["1 of 2 locations"])["1 of 2 locations"])
            try recordReview(host, name: "app-review-retained-locations", scheme: scheme)
            try sendKey("\u{1b}", code: 53, window: window)
            try await Task.sleep(for: .milliseconds(20))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(try searchField("Find a file or location", in: host).stringValue, "Studio Footage")
            XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === scroll })
            XCTAssertEqual(host.convert(scroll.bounds, from: scroll), viewport)
            // Lazy stacks can revise estimated heights above the viewport.
            // Measure the displayed rows rather than the document's clip origin.
            let returnedRows = try RenderedViewText.frames(in: host, labels: rowLabels, region: viewport)
            for label in rowLabels {
                XCTAssertEqual(try XCTUnwrap(returnedRows[label], label).midY,
                               try XCTUnwrap(beforeRows[label], label).midY, accuracy: 2, label)
            }
            try recordReview(host, name: "app-review-returned", scheme: scheme)
            try search("", using: find)
            host.layoutSubtreeIfNeeded()
            try sendKey("\r", code: 36, window: window)
            for _ in 0..<50 {
                if await ReviewFixtureTransport.shared.writes(token) == ["approve", "execute"], !store.cleaning { break }
                try await Task.sleep(for: .milliseconds(20))
            }
            let controlWrites = await ReviewFixtureTransport.shared.writes(token)
            XCTAssertEqual(controlWrites, ["approve", "execute"])
        }
    }

    func testChangedAppReviewForbidsRetryAndKeepsItsExactLocation() async throws {
        let app = "/Applications/Harbor Studio.app"
        let scope = AppReviewScope(name: "Harbor Studio", path: app, applicationMissing: false, complete: true, outside: [])
        let item = PlanItem(path: app, bytes: 4096, safety: "caution", action: .init(kind: "trash"))
        let plan = Plan(id: "stale-app-review", created: "", expires: "2100-01-01T00:00:00Z",
                        source: "native-apps", items: [item], bytes: 4096, appReview: scope)
        for scheme in [ColorScheme.light, .dark] {
            let token = "app-review-changed-" + UUID().uuidString
            await ReviewFixtureTransport.shared.register(token, reviews: [PendingReview(plan: plan)])
            addTeardownBlock { await ReviewFixtureTransport.shared.unregister(token) }
            await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/plans/\(plan.id)/execute", status: 409,
                data: Data(#"{"error":"application inspection changed; inspect the app again","code":"app-inspection-changed"}"#.utf8))
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [ReviewURLProtocol.self]
            let session = URLSession(configuration: config)
            defer { session.invalidateAndCancel() }
            let store = EbbStore()
            store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session))
            store.supportsReviewLifecycle = true
            let (host, window) = AppLibraryFixture.mount(
                PlanReviewView(store: store, plan: plan, approveOnly: false).environment(\.colorScheme, scheme),
                size: CGSize(width: 820, height: 502), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let visiblePath = String(app.dropFirst())
            let starting = try RenderedViewText.frames(in: host, labels: [visiblePath, "Move 1 item to Trash"])
            XCTAssertNotNil(starting[visiblePath])
            try sendKey("\r", code: 36, window: window)
            for _ in 0..<80 {
                if await ReviewFixtureTransport.shared.reads(token).contains("reviews"), !store.cleaning { break }
                try await Task.sleep(for: .milliseconds(15))
            }
            host.layoutSubtreeIfNeeded()
            try recordReview(host, name: "changed-app-review", scheme: scheme)
            let labels = [visiblePath, "App check required", "This review is out of date", "files moved", "Back to Apps", "Move 1 item to Trash"]
            let changed = try RenderedViewText.frames(in: host, labels: labels + ["The app moves to Trash"])
            for label in labels { XCTAssertNotNil(changed[label], label) }
            XCTAssertNil(changed["The app moves to Trash"])
            XCTAssertEqual(try XCTUnwrap(changed[visiblePath]).midY, try XCTUnwrap(starting[visiblePath]).midY, accuracy: 2)
            try sendKey("\r", code: 36, window: window)
            try await Task.sleep(for: .milliseconds(50))
            let writes = await ReviewFixtureTransport.shared.writes(token)
            XCTAssertEqual(writes, ["approve", "execute"])
        }
    }

    func testLostFileAccessShowsWhyApprovalStoppedWithoutExecuting() async throws {
        let file = "/Studio/Sessions/Field recording.wav"
        let item = PlanItem(path: file, bytes: 4096, safety: "caution", action: .init(kind: "trash"))
        let plan = Plan(id: "unreadable-file", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: [item], bytes: 4096)
        let token = UUID().uuidString
        await ReviewFixtureTransport.shared.register(token, reviews: [PendingReview(plan: plan)])
        addTeardownBlock { await ReviewFixtureTransport.shared.unregister(token) }
        let message = "Cannot verify the reviewed item: access denied. Restore access to this location and review again (\(file))"
        let payload = try JSONSerialization.data(withJSONObject: ["error": message, "code": "review-item-unavailable"])
        await ReviewFixtureTransport.shared.respondWith(token, method: "POST", path: "/plans/\(plan.id)/approve", status: 409, data: payload)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let store = EbbStore()
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session))
        store.supportsReviewLifecycle = true
        let (host, window) = AppLibraryFixture.mount(PlanReviewView(store: store, plan: plan, approveOnly: false),
                                                     size: CGSize(width: 820, height: 502))
        defer { window.contentView = nil }
        try sendKey("\r", code: 36, window: window)
        for _ in 0..<80 {
            if await ReviewFixtureTransport.shared.reads(token).contains("reviews"), !store.cleaning { break }
            try await Task.sleep(for: .milliseconds(15))
        }
        host.layoutSubtreeIfNeeded()
        XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["access denied"])["access denied"])
        XCTAssertNil(store.currentSavedLocationIssue)
        let writes = await ReviewFixtureTransport.shared.writes(token)
        XCTAssertEqual(writes, ["approve"])
    }

    private func recordReview(_ host: NSView, name: String, scheme: ColorScheme) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let file = "\(name)-\(scheme == .dark ? "dark" : "light").png"
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(file))
    }

    private func sendKey(_ key: String, code: UInt16, modifiers: NSEvent.ModifierFlags = [], window: NSWindow) throws {
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code))
        if modifiers == .command || code == 53 { XCTAssertTrue(window.performKeyEquivalent(with: event)) }
        else { window.sendEvent(event) }
    }

    private func searchField(_ prompt: String, in host: NSView) throws -> NSSearchField {
        try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first {
            $0.placeholderAttributedString?.string == prompt
        })
    }

    private func search(_ query: String, using field: NSSearchField) throws {
        field.stringValue = query
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(field.action), to: field.target, from: field))
    }

    func testOutsideReviewSeparatesProtectionFromSelectionAndSearchesRecordedEvidence() throws {
        let legacy = try JSONDecoder().decode(AppReviewLocation.self, from: Data(
            #"{"path":"/SampleDisk/Archive/Legacy Receipt","reason":"Earlier inspection reason."}"#.utf8))
        XCTAssertNil(legacy.disposition)
        let kept = AppReviewLocation(path: "/SampleDisk/Shared Team/Studio Cache", reason: "Shared with another app.", disposition: "kept")
        let unselected = AppReviewLocation(path: "/SampleDisk/Private Team/Studio Cache", reason: "Not selected for this review.", disposition: "unselected")
        let offscreen = AppReviewLocation(path: "/SampleDisk/Archive/Last Receipt", reason: "Current ownership unverified.", disposition: "kept")
        let extras = (1...80).map { index in
            AppReviewLocation(path: "/SampleDisk/Archive/Receipt \(index)", reason: "Unrecognized future disposition.", disposition: "future")
        }
        let locations = [unselected, kept, legacy] + extras + [offscreen]
        for scheme in [ColorScheme.light, .dark] {
            let (host, window) = AppLibraryFixture.mount(
                PlanKeptLocationsView(appLocations: locations, onClose: {}).environment(\.colorScheme, scheme),
                size: CGSize(width: 720, height: 474), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            let action = try XCTUnwrap(field.action)
            let baseline = host.convert(field.bounds, from: field)
            func search(_ query: String, labels: [String]) throws -> [String: CGRect] {
                field.stringValue = query
                XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
                host.layoutSubtreeIfNeeded()
                XCTAssertEqual(host.convert(field.bounds, from: field), baseline)
                return try RenderedViewText.frames(in: host, labels: labels)
            }
            let headings = ["Kept by ebb", "Not selected", "Other recorded locations"]
            let initial = try RenderedViewText.frames(in: host, labels: headings + [kept.path, unselected.path, legacy.reason])
            for heading in headings { XCTAssertNotNil(initial[heading], heading) }
            for label in [kept.path, unselected.path, legacy.reason] { XCTAssertNotNil(initial[label], label) }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory)
                    .appendingPathComponent("app-review-grouped-outside-\(scheme == .dark ? "dark" : "light").png"))
            }
            let protected = try search("ownership unverified", labels: ["1 of 84 locations", offscreen.path, kept.path, unselected.path])
            XCTAssertNotNil(protected["1 of 84 locations"])
            XCTAssertNotNil(protected[offscreen.path])
            XCTAssertNil(protected[kept.path])
            XCTAssertNil(protected[unselected.path])
            let byPath = try search("Private Team", labels: [unselected.path, kept.path, unselected.reason])
            XCTAssertNotNil(byPath[unselected.path])
            XCTAssertNotNil(byPath[unselected.reason])
            XCTAssertNil(byPath[kept.path])
            let empty = "No matching locations or reasons"
            XCTAssertNotNil(try search("No such evidence", labels: [empty])[empty])
            XCTAssertNotNil(try search("", labels: [legacy.reason])[legacy.reason])
        }
    }

    func testOutsideReviewFilterAndTheFollowingScrollShareTheSameViewport() async throws {
        let other = AppReviewLocation(path: "/SampleDisk/Other/Preferences", reason: "Earlier check.", disposition: "kept")
        let matching = (1...24).map { index in
            AppReviewLocation(path: "/SampleDisk/Studio Footage/Retained-\(index).mov", reason: "Shared with another app.", disposition: "kept")
        }
        for (mode, scheme) in [(PlanKeptLocationsView.Mode.outsideReview, ColorScheme.dark), (.selectionChanges, .light)] {
            let (host, window) = AppLibraryFixture.mount(
                PlanKeptLocationsView(appLocations: [other] + matching, mode: mode, onClose: {}).environment(\.colorScheme, scheme),
                size: CGSize(width: 720, height: 474), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let field = try searchField(mode == .outsideReview ? "Find locations or evidence" : "Find locations", in: host)
            let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            let viewport = host.convert(scroll.bounds, from: scroll)
            scroll.contentView.scroll(to: CGPoint(x: 0, y: 176))
            scroll.reflectScrolledClipView(scroll.contentView)
            XCTAssertGreaterThan(scroll.documentVisibleRect.minY, 100)
            try search("Studio Footage", using: field)
            host.layoutSubtreeIfNeeded()
            XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: [matching[0].path])[matching[0].path])
            XCTAssertEqual(scroll.documentVisibleRect.minY, 0, accuracy: 1)
            scroll.contentView.scroll(to: CGPoint(x: 0, y: 144))
            scroll.reflectScrolledClipView(scroll.contentView)
            try await Task.sleep(for: .milliseconds(25))
            host.layoutSubtreeIfNeeded()
            XCTAssertGreaterThan(scroll.documentVisibleRect.minY, 90)
            XCTAssertEqual(host.convert(scroll.bounds, from: scroll), viewport)
            try recordReview(host, name: "kept-app-positions", scheme: scheme)
        }
    }

    func testOutsideReviewFindsRecordedAppAndServiceEvidence() throws {
        let other = ApplicationRelatedMatch(name: "Harbor Archive", path: "/Applications/Harbor Evening Archive.app",
                                            bundleId: "org.example.harbor", kind: "same-identifier")
        let program = "/Applications/Harbor Earlier.app/Contents/MacOS/StudioWorker"
        let duplicatePlist = "/Library/LaunchAgents/Conflicting Worker.plist"
        let service = ApplicationLaunchAgentReference(label: "org.example.harbor.maintenance", target: program,
            targetKind: "program", match: "earlier-path", conflictPath: duplicatePlist, scope: "shared")
        let preferences = AppReviewLocation(path: "/SampleDisk/Preferences/harbor.plist", reason: "May share these preferences.",
                                            disposition: "kept", otherApplication: other)
        let agent = AppReviewLocation(path: "/SampleDisk/LaunchAgents/studio.plist", reason: "Earlier configuration stays in place.",
                                      disposition: "kept", launchAgent: service)
        let legacy = try JSONDecoder().decode(AppReviewLocation.self, from: Data(
            #"{"path":"/SampleDisk/Earlier Receipt","reason":"Reason from an earlier helper."}"#.utf8))
        XCTAssertNil(legacy.otherApplication)
        XCTAssertNil(legacy.launchAgent)
        for scheme in [ColorScheme.light, .dark] {
            let (host, window) = AppLibraryFixture.mount(
                PlanKeptLocationsView(appLocations: [preferences, agent, legacy], onClose: {}).environment(\.colorScheme, scheme),
                size: CGSize(width: 720, height: 474), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSSearchField }.first)
            let action = try XCTUnwrap(field.action)
            let fieldFrame = host.convert(field.bounds, from: field)
            let initial = try RenderedViewText.frames(in: host, labels: [preferences.path, agent.path, "Copy app path", "Configured program"])
            XCTAssertNotNil(initial[preferences.path])
            XCTAssertNotNil(initial[agent.path])
            XCTAssertNil(initial["Copy app path"])
            XCTAssertNil(initial["Configured program"])
            func assertSearch(_ query: String, sees labels: [String], hides hidden: String) throws {
                field.stringValue = query
                XCTAssertTrue(NSApp.sendAction(action, to: field.target, from: field))
                host.layoutSubtreeIfNeeded()
                XCTAssertEqual(host.convert(field.bounds, from: field), fieldFrame)
                let frames = try RenderedViewText.frames(in: host, labels: labels + [hidden])
                for label in labels { XCTAssertNotNil(frames[label], label) }
                XCTAssertNil(frames[hidden])
            }
            try assertSearch("Evening Archive", sees: [preferences.path, "Matching app", other.name, "Show evidence"],
                             hides: agent.path)
            try assertSearch("StudioWorker", sees: [agent.path, "Service", "Show evidence"],
                             hides: preferences.path)
            try assertSearch("Conflicting Worker", sees: [agent.path, "Service", "Show evidence"],
                             hides: preferences.path)
            try assertSearch("Earlier Receipt", sees: [legacy.path, legacy.reason], hides: "Show evidence")
        }
    }

    func testReviewShowsTheActualActionAndRecoveryAboveTheSameFooter() throws {
        let size = CGSize(width: 820, height: 450)
        let fixtures = [
            ("trash", "Move 1 item to Trash", "Files in Trash still use disk space"),
            ("delete", "Permanently delete 1 item", "cannot be restored from Removed files"),
            ("empty-trash", "Empty Trash", "permanently deletes the items included"),
            ("command", "Run cleanup tools", "changes cannot be undone"),
        ]
        for scheme in [ColorScheme.light, .dark] {
            var footerBaseline: CGFloat?
            for (kind, action, recovery) in fixtures {
                let item = PlanItem(path: container, bytes: 8192, safety: "caution", action: .init(kind: kind))
                let plan = Plan(id: kind, created: "2026-11-17T00:00:00Z", expires: "2100-01-01T00:00:00Z",
                                source: "ui", items: [item], bytes: 8192)
                let view = PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false)
                    .environment(\.colorScheme, scheme)
                let (host, window) = AppLibraryFixture.mount(view, size: size,
                    appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                let height: CGFloat = 157
                let footer = CGRect(x: 0, y: host.isFlipped ? size.height - height : 0,
                                    width: size.width, height: height)
                let labels = try RenderedViewText.frames(in: host, labels: [action, recovery, "Cancel"], region: footer)
                let button = try XCTUnwrap(labels[action], kind)
                let explanation = try XCTUnwrap(labels[recovery], kind)
                let later = try XCTUnwrap(labels["Cancel"], kind)
                XCTAssertLessThan(later.maxX, button.minX, kind)
                XCTAssertTrue(host.isFlipped ? explanation.maxY < button.minY : explanation.minY > button.maxY, kind)
                if let footerBaseline { XCTAssertEqual(button.midY, footerBaseline, accuracy: 2, kind) }
                else { footerBaseline = button.midY }
            }
        }
    }

    func testLongAppNameCannotPushOutTheResetConsequence() throws {
        let size = CGSize(width: 820, height: 450)
        let name = "Atelier İstanbul — 音声編集・映像制作 Suite: Enterprise Shared Projects and Collaboration Studio"
        let item = PlanItem(path: container, bytes: 8192, safety: "caution", action: .init(kind: "trash"),
                            appContext: .init(name: name, role: "data", relation: "container-metadata"))
        let plan = Plan(id: "app-reset", created: "", expires: "2100-01-01T00:00:00Z", source: "native-app-reset",
                        items: [item], bytes: 8192)
        for scheme in [ColorScheme.light, .dark] {
            let appearance = scheme == .dark ? "dark" : "light"
            let view = PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: size, appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
                    to: URL(fileURLWithPath: directory).appendingPathComponent("app-reset-long-\(appearance).png")
                )
            }
            let labels = ["stays installed", "Atelier", "Move 1 item to Trash", "File and location"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(frames[label], "\(appearance): \(label)") }
            let consequence = try XCTUnwrap(frames["stays installed"])
            let app = try XCTUnwrap(frames["Atelier"])
            let lineSpacing = host.isFlipped ? app.midY - consequence.midY : consequence.midY - app.midY
            XCTAssertGreaterThan(lineSpacing, 10, "The reset effect should be above the app name")
        }
    }

    func testTrashReviewDistinguishesExistingContentsFromNewMoves() throws {
        let items = [
            PlanItem(path: "/Volumes/Studio/.Trashes/501", title: "Trash on Studio", bytes: 32_000_000, safety: "caution",
                     action: .init(kind: "empty-trash"), trashContents: [.init(name: "Draft project", folder: true), .init(name: "old notes.txt"),
                                     .init(name: "Camera masters", keptReason: "Protected")], trashSizeScoped: true),
            PlanItem(path: "/Volumes/Studio/Library/Installer.dmg", bytes: 64_000_000, safety: "caution",
                     action: .init(kind: "trash"))
        ]
        let plan = Plan(id: "trash-mixed", created: "", expires: "2100-01-01T00:00:00Z",
                        source: "ui", items: items, bytes: 96_000_000, needsApproval: true)
        let size = CGSize(width: 820, height: 616)
        for scheme in [ColorScheme.light, .dark] {
            let view = PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: size,
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }

            let existing = "First delete 2 from Trash permanently. Keep 1"
            let newlyTrashed = "1 to Trash"
            let buttonText = "Clean up 2 items"
            let labels = try RenderedViewText.frames(in: host,
                labels: [existing, newlyTrashed, "Uses space", "Restore in Removed files", buttonText, "Trash on Studio", "Review contents"])
            XCTAssertNotNil(labels["Trash on Studio"])
            XCTAssertNotNil(labels["Review contents"])
            let button = try XCTUnwrap(labels[buttonText])
            for consequence in [existing, newlyTrashed, "Uses space", "Restore in Removed files"] {
                let explanation = try XCTUnwrap(labels[consequence])
                XCTAssertTrue(host.isFlipped ? explanation.maxY < button.minY : explanation.minY > button.maxY)
            }
        }
    }

    func testEveryMixedConsequenceIsVisibleWithoutMovingTheConfirmation() throws {
        let items = [
            PlanItem(path: "/Fixture/installer.dmg", bytes: 8192, safety: "caution", action: .init(kind: "trash")),
            PlanItem(path: "/Fixture/cache", bytes: 4096, safety: "caution", action: .init(kind: "delete")),
            PlanItem(path: "/Fixture/.Trash", bytes: 2048, safety: "caution", action: .init(kind: "empty-trash")),
            PlanItem(path: "/Fixture/tool", safety: "caution", action: .init(kind: "command")),
            PlanItem(path: "/Fixture/other", safety: "caution", action: .init(kind: "future-action")),
        ]
        let size = CGSize(width: 820, height: 640)
        let effects = ["Reviewed Trash items are permanently deleted first", "1 item will be permanently deleted",
                       "1 to Trash", "Cleanup tools and other actions cannot be undone"]
        let action = "Clean up 5 items"
        for scheme in [ColorScheme.light, .dark] {
            var confirmationY: CGFloat?
            var listHeight: CGFloat?
            for expired in [false, true] {
                let plan = Plan(id: "mixed", created: "", expires: expired ? "2000-01-01T00:00:00Z" : "2100-01-01T00:00:00Z",
                                source: "ui", items: items, bytes: 14336, needsApproval: true)
                let (host, window) = AppLibraryFixture.mount(
                    PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme),
                    size: size, appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                if !expired, let directory = ProcessInfo.processInfo.environment["EBB_QA_MIXED_REVIEW_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let file = "mixed-review-\(scheme == .dark ? "dark" : "light").png"
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
                        to: URL(fileURLWithPath: directory).appendingPathComponent(file))
                }
                let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
                let labels = expired ? ["Review expired", action] : effects + ["Uses space", "Restore in Removed files", action]
                let footerHeight: CGFloat = 160
                let region = CGRect(x: 0, y: host.isFlipped ? size.height - footerHeight : 0, width: size.width, height: footerHeight)
                let frames = try RenderedViewText.frames(in: host, labels: labels, region: region)
                let button = try XCTUnwrap(frames[action])
                for effect in labels.dropLast() {
                    guard let text = frames[effect] else {
                        XCTFail("Missing footer text: \(effect) (\(scheme))")
                        continue
                    }
                    XCTAssertTrue(host.isFlipped ? text.maxY < button.minY : text.minY > button.maxY, effect)
                }
                if !expired {
                    let first = try XCTUnwrap(frames[effects[0]])
                    let second = try XCTUnwrap(frames[effects[1]])
                    let third = try XCTUnwrap(frames[effects[2]])
                    let fourth = try XCTUnwrap(frames[effects[3]])
                    for phrase in ["Uses space", "Restore in Removed files"] {
                        XCTAssertEqual(try XCTUnwrap(frames[phrase]).midY, third.midY, accuracy: 3)
                    }
                    // Vision reports glyph bounds. Different ascenders and descenders can shift their midpoint.
                    XCTAssertEqual(first.midY, second.midY, accuracy: 3)
                    XCTAssertEqual(third.midY, fourth.midY, accuracy: 3)
                    XCTAssertGreaterThan(abs(first.midY - third.midY), 13)
                    // Vision sometimes groups a leading symbol and its text in the same word box.
                    // Search the text lane after the 16 pt symbol, using the actual grid columns.
                    func paintedLeadingEdge(_ label: CGRect, column: CGFloat) throws -> CGFloat {
                        try RenderedViewPixels.inkBounds(in: host,
                            region: CGRect(x: column + 19, y: label.midY - 8, width: 40, height: 16)).minX
                    }
                    let firstColumn: CGFloat = 20
                    let secondColumn = size.width / 2 + 8
                    XCTAssertEqual(try paintedLeadingEdge(first, column: firstColumn),
                                   try paintedLeadingEdge(third, column: firstColumn), accuracy: 1)
                    XCTAssertEqual(try paintedLeadingEdge(second, column: secondColumn),
                                   try paintedLeadingEdge(fourth, column: secondColumn), accuracy: 1)
                    XCTAssertLessThan(first.maxX, second.minX - 8)
                    XCTAssertLessThan(third.maxX, fourth.minX - 8)
                    XCTAssertLessThan(fourth.maxX, size.width - 20)
                }
                if let confirmationY, let listHeight {
                    XCTAssertEqual(button.midY, confirmationY, accuracy: 2)
                    XCTAssertEqual(scroll.frame.height, listHeight, accuracy: 1)
                } else {
                    confirmationY = button.midY
                    listHeight = scroll.frame.height
                }
            }
        }
    }

    func testProtectedTrashScopeIsVisibleBeforeOpeningDetails() throws {
        for (scheme, scoped) in [(ColorScheme.light, false), (.dark, true)] {
            let item = PlanItem(path: "/Volumes/Studio/.Trashes/501", title: "Trash on Studio", bytes: 65_536,
                                safety: "caution", action: .init(kind: "empty-trash"),
                                trashContents: [.init(name: "Archive", folder: true, keptReason: "Contains a protected item"),
                                                .init(name: "Draft")], trashSizeScoped: scoped)
            let plan = Plan(id: "partial-trash", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                            items: [item], bytes: item.bytes, needsApproval: true)
            let (host, window) = AppLibraryFixture.mount(
                PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme),
                size: CGSize(width: 820, height: 450), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["Delete 1 Trash item", "1 item stays in Trash", "1 to delete", "1 to keep", "Review contents",
                          scoped ? DiskFormat.bytes(item.bytes) : "Size unavailable"]
            let frames = try RenderedViewText.frames(in: host, labels: labels + ["Empty Trash"])
            for label in labels { XCTAssertNotNil(frames[label], label) }
            XCTAssertNil(frames["Empty Trash"])
            if !scoped { XCTAssertNil(try RenderedViewText.frames(in: host, labels: [DiskFormat.bytes(item.bytes)])[DiskFormat.bytes(item.bytes)]) }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let name = scheme == .dark ? "protected-trash-dark.png" : "protected-trash-light.png"
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(
                    to: URL(fileURLWithPath: directory).appendingPathComponent(name))
            }
        }
    }

    func testTrashDetailsShowKeptAndPlannedBranches() throws {
        let kept = "Personal Archive"
        let reason = "Contains a protected document"
        let planned = "Unused Studio Installer.dmg"
        let location = "/Volumes/Studio/.Trashes/501"
        let item = PlanItem(path: location, title: "Trash on Studio", safety: "caution", action: .init(kind: "empty-trash"),
                            trashContents: [.init(name: kept, folder: true, keptReason: reason), .init(name: planned)])
        XCTAssertEqual(PlanItemPresentation(item: item).detailFields.first?.1, location)
        for scheme in [ColorScheme.light, .dark] {
            let view = PlanItemDetails(item: item, onClose: {}).environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 820, height: 430),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let file = scheme == .dark ? "trash-contents-dark.png" : "trash-contents-light.png"
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: directory).appendingPathComponent(file))
            }
            let wanted = ["Back to items", "Trash on Studio", "Trashes/501", "Copy location", "Staying in Trash", kept, reason,
                          "Planned permanent removal", planned]
            let frames = try RenderedViewText.frames(in: host, labels: wanted)
            for label in wanted { XCTAssertNotNil(frames[label], label) }
        }
        let filtered = PlanTrashContents(item: item, query: "installer")
        let (host, window) = AppLibraryFixture.mount(filtered, size: CGSize(width: 640, height: 170))
        defer { window.contentView = nil }
        let frames = try RenderedViewText.frames(in: host, labels: [kept, planned])
        XCTAssertNotNil(frames[planned])
        XCTAssertNil(frames[kept])
    }

    func testMixedReviewKeepsConsequencesAndAlignedFileColumnsVisible() throws {
        let items = [
            PlanItem(path: "/Studio Archive/Project North/Render Cache/Editing Studio.dmg", bytes: 1_200_000_000, safety: "caution", action: .init(kind: "trash")),
            PlanItem(path: "/Studio Archive/Project South/Render Cache/Editing Studio.dmg", bytes: 42_000_000, safety: "regenerable", action: .init(kind: "delete")),
            PlanItem(path: "/Studio Archive/Library/Caches/Photos Preview Tool", bytes: 800_000, safety: "regenerable", action: .init(kind: "command")),
            PlanItem(path: "/Studio Archive/Archives/Project Reference.pdf", bytes: 200, safety: "caution", action: .init(kind: "delete"), blocked: "This file changed after scanning."),
            PlanItem(path: "/Studio Archive/Library/Photos Library.photoslibrary", bytes: 100, safety: "system", action: .init(kind: "manual")),
            PlanItem(path: "/Studio Archive/Other/Archived Asset", bytes: 10, safety: "caution", action: .init(kind: "future-action"))
        ]
        let plan = Plan(id: "mixed", created: "", expires: "2100-01-01T00:00:00Z", source: "ui", items: items, bytes: 1_242_800_010, needsApproval: true)
        let size = CGSize(width: 820, height: 640)
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let view = PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: size, appearance: NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let aboveList: CGFloat = 214
            let header = CGRect(x: 0, y: host.isFlipped ? 0 : size.height - aboveList, width: size.width, height: aboveList)
            let labels = ["To Trash", "Permanent deletion", "Cleanup tools", "Other actions", "Kept", "Total size", "File and location"]
            let tops = try RenderedViewText.frames(in: host, labels: labels, region: header)
            for label in labels { XCTAssertNotNil(tops[label], label) }
            let tallyYs = try labels.prefix(5).map { try XCTUnwrap(tops[$0], $0).midY }
            for y in tallyYs { XCTAssertEqual(y, tallyYs[0], accuracy: 2) }
            let ordered = try ["Permanent deletion", "Cleanup tools", "Other actions", "To Trash", "Kept"]
                .map { try XCTUnwrap(tops[$0], $0).minX }
            XCTAssertEqual(ordered, ordered.sorted())
            let consequences = ["1 item will be permanently deleted", "1 to Trash", "Uses space", "Restore in Removed files",
                                "permanent deletion cannot be undone", "Clean up 4 items"]
            let rows = try RenderedViewText.frames(in: host, labels: ["Delete permanently"] + consequences)
            let action = try XCTUnwrap(rows["Delete permanently"])
            let titleRegion = CGRect(x: 0, y: action.midY - 11, width: action.minX - 16, height: 22)
            let titles = try RenderedViewText.frames(in: host, labels: ["Editing Studio.dmg"], region: titleRegion)
            let filename = try XCTUnwrap(titles["Editing Studio.dmg"])
            XCTAssertEqual(filename.midY, action.midY, accuracy: 3)
            XCTAssertLessThan(filename.maxX, action.minX)
            let detailY = host.isFlipped ? action.maxY : action.minY - 26
            let detailsRegion = CGRect(x: 0, y: detailY, width: size.width, height: 26)
            let details = try RenderedViewText.frames(in: host, labels: ["Project South", "Cannot be undone"], region: detailsRegion)
            XCTAssertLessThan(try XCTUnwrap(details["Project South"]).maxX, try XCTUnwrap(details["Cannot be undone"]).minX)
            for label in consequences { XCTAssertNotNil(rows[label], label) }
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("cleanup-mixed-\(appearance).png"))
            }
        }
    }

    func testSameFilenameReviewMakesTheDistinctFoldersVisibleInBothAppearances() throws {
        let common = "/Volumes/Studio Archive/Client Projects/International Documentary Production/2026 Finishing and Delivery"
        let name = "Harbor Master.pdf"
        let branches = ["North Review", "South Review"]
        let paths = branches.map { common + "/" + $0 + "/Approved Materials/Studio Exports/Print and Digital Reference/" + name }
        let items = [PlanItem(path: paths[0], bytes: 4096, safety: "caution", action: .init(kind: "trash")),
                      PlanItem(path: paths[1], bytes: 4096, safety: "regenerable", action: .init(kind: "delete"))]
        let plan = Plan(id: "same-name", created: "", expires: "2100-01-01T00:00:00Z", source: "ui",
                        items: items, bytes: 8192, needsApproval: true)
        for scheme in [ColorScheme.light, .dark] {
            let view = PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false).environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 820, height: 616),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let pairs = [(branches[0], "Move to Trash"), (branches[1], "Delete permanently")]
            let visible = try RenderedViewText.frames(in: host, labels: pairs.flatMap { [$0.0, $0.1] })
            for (folder, action) in pairs {
                let folderFrame = try XCTUnwrap(visible[folder], "The differing folder must fit before requiring Details")
                let actionFrame = try XCTUnwrap(visible[action])
                XCTAssertLessThan(folderFrame.maxX, actionFrame.minX)
                XCTAssertLessThan(abs(folderFrame.midY - actionFrame.midY), 35, "The action belongs to this file")
            }
        }
    }

    func testReviewLocationsUseKeptPathsAndRetainNestedAndContextualIdentity() {
        let originals = "/Studio/Originals/Edition 2026/Exports/Harbor.pdf"
        let proof = "/Studio/Proofs/Edition 2026/Exports/Harbor.pdf"
        let parent = "/Studio/Editorial/Footage.mov"
        let nested = "/Studio/Editorial/Editorial/Footage.mov"
        let unique = "/Studio/Editorial/Unrelated.txt"
        let contextual = PlanItem(path: "/Studio/Editorial/session.recent", safety: "caution", action: .init(kind: "trash"),
                                  appContext: .init(name: "Harbor", role: "data", relation: "recent-documents"))
        let items = [proof, parent, nested, unique].map { PlanItem(path: $0, safety: "caution", action: .init(kind: "trash")) }
        let labels = PlanReviewLocations.labels(for: items + [contextual], keeping: [originals, "/Studio/Other/session.recent"])
        XCTAssertEqual(labels, [0: "Proofs › … › Exports", 1: "Editorial", 2: "Editorial › Editorial"])
        XCTAssertEqual(PlanItemPresentation(item: contextual).displayLocation, contextual.path)
        XCTAssertTrue(PlanReviewLocations.labels(for: [items[0], items[0]], keeping: []).isEmpty)
    }

    func testEmptyReviewShowsWhyThereIsNoAction() throws {
        let plan = Plan(id: "empty", created: "", expires: "2100-01-01T00:00:00Z", source: "ui")
        let (host, window) = AppLibraryFixture.mount(PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false),
                                                       size: CGSize(width: 820, height: 450))
        defer { window.contentView = nil }
        let labels = ["No planned actions", "No files in this review", "Cancel"]
        let frames = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(frames[label], label) }
    }

    func testOpenReviewExplainsExpiryWithoutMovingTheConfirmationOrFileList() async throws {
        let expires = Date().addingTimeInterval(4)
        let item = PlanItem(path: "/Studio Archive/Exports/Harbor Master.pdf", bytes: 4096,
                            safety: "caution", action: .init(kind: "trash"))
        let plan = Plan(id: "expiry", created: "", expires: Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(expires),
                        source: "ui", items: [item], bytes: item.bytes, needsApproval: true)
        let (host, window) = AppLibraryFixture.mount(PlanReviewView(store: EbbStore(), plan: plan, approveOnly: false),
                                                       size: CGSize(width: 820, height: 450))
        defer { window.contentView = nil }
        let labels = ["Review expired", "Move 1 item to Trash", "File and location"]
        let before = try RenderedViewText.frames(in: host, labels: labels)
        XCTAssertNil(before["Review expired"])
        XCTAssertTrue(plan.isUnexpired, "The first rendering must precede the deadline")

        let wait = max(0, expires.timeIntervalSinceNow) + 0.3
        try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
        host.layoutSubtreeIfNeeded()
        let after = try RenderedViewText.frames(in: host, labels: labels)
        XCTAssertNotNil(after["Review expired"])
        for label in labels.dropFirst() {
            let initial = try XCTUnwrap(before[label], label)
            let expired = try XCTUnwrap(after[label], label)
            XCTAssertEqual(initial.midX, expired.midX, accuracy: 2, label)
            XCTAssertEqual(initial.midY, expired.midY, accuracy: 2, label)
        }
    }
}
