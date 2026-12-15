import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class FirstScanWorkspaceTests: XCTestCase {
    func testFirstScanKeepsItsWelcomeAnchorsAndReportsWorkInPlace() async throws {
        try await checkFirstScan(appearance: "light", scheme: .light)
        try await checkFirstScan(appearance: "dark", scheme: .dark)
    }

    private func checkFirstScan(appearance: String, scheme: ColorScheme) async throws {
        let store = EbbStore()
        store.status = status()
        let token = UUID().uuidString
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        let sample = Data(#"{"epoch":1,"folder":{"id":0,"bytes":5000000000,"files":340,"matches":2,"folders":[{"id":1,"name":"Recordings","bytes":3200000000},{"id":2,"name":"Sketches","bytes":1450000000}]}}"#.utf8)
        await transport.respondWith(token, path: "/scans/preview", data: sample)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: token, session: session))
        store.engineCapabilities.insert("live-folders-v1")
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store).environment(\.colorScheme, scheme),
            size: CGSize(width: 1200, height: 740), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
        defer { window.contentView = nil }
        let footer = CGRect(x: 88, y: 704, width: 390, height: 36)
        let welcome = CGRect(x: 115, y: 130, width: 600, height: 454)
        let heading = "See where"
        let idle = try RenderedViewText.frames(in: host, labels: [heading, "space goes", "Start scan", "Scan location",
            "Owned samples", "Choose a location", "Scanning never removes files"], region: welcome)
        let guideLabels = ["After the scan", "Example folder", "Projects", "Photos", "Downloads",
                           "Explore your storage", "Review what could go", "before you confirm"]
        let guide = try RenderedViewText.frames(in: host, labels: guideLabels,
            region: CGRect(x: 655, y: 130, width: 525, height: 490))
        for label in guideLabels { XCTAssertNotNil(guide[label], "First-run guide: \(label)") }
        let guideTitle = try XCTUnwrap(guide["After the scan"])
        XCTAssertGreaterThan(guideTitle.minX, try XCTUnwrap(idle["Choose a location"]).maxX)
        XCTAssertLessThan(guideTitle.maxY, try XCTUnwrap(guide["Review what could go"]).minY)
        XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is NSScrollView })
        let initialHeading = try XCTUnwrap(idle[heading])
        let headingTop = try XCTUnwrap(RenderedHeadingPixels.topEdges(in: host, headings: [initialHeading]).first)
        let headingStart = try XCTUnwrap(RenderedHeadingPixels.leadingEdges(in: host, headings: [initialHeading]).first)
        let initialAction = try XCTUnwrap(idle["Start scan"])
        XCTAssertNotNil(idle["space goes"])
        XCTAssertNotNil(idle["Scan location"])
        XCTAssertNotNil(idle["Choose a location"])
        let location = try XCTUnwrap(idle["Owned samples"])
        let protection = try XCTUnwrap(idle["Scanning never removes files"])
        XCTAssertLessThan(location.maxY, initialAction.minY)
        XCTAssertLessThan(initialAction.maxY, protection.minY)
        let initialFooter = try XCTUnwrap(try RenderedViewText.frames(in: host, labels: ["Ready to scan"], region: footer)["Ready to scan"])
        let divider = CGRect(x: 510, y: 701, width: 190, height: 6)
        func dividerPixels() throws -> Data {
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return try RenderedViewPixels.bytes(in: bitmap, pointSize: host.bounds.size, topRect: divider)
        }
        let initialDivider = try dividerPixels()

        func capture(_ stage: String) throws {
            guard let directory = ProcessInfo.processInfo.environment["EBB_FIRST_SCAN_RENDER_DIR"] else { return }
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let path = URL(fileURLWithPath: directory).appendingPathComponent("\(stage)-\(appearance).png")
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: path)
        }

        func check(_ feedback: String, action: String? = nil, stage: String) throws {
            host.layoutSubtreeIfNeeded()
            let current = try RenderedViewText.frames(in: host, labels: [heading, feedback, action ?? feedback], region: welcome)
            XCTAssertNotNil(current[feedback], "Welcome: \(stage)")
            if let action {
                if let frame = current[action] { XCTAssertEqual(frame.midY, initialAction.midY, accuracy: 2, stage) }
                else { XCTFail("Missing action \(action): \(stage)") }
            }
            XCTAssertNotNil(current[heading], stage)
            XCTAssertEqual(try RenderedHeadingPixels.leadingEdges(in: host, headings: [initialHeading]).first, headingStart, stage)
            XCTAssertEqual(try RenderedHeadingPixels.topEdges(in: host, headings: [initialHeading]).first, headingTop, stage)
            if let label = try RenderedViewText.frames(in: host, labels: [feedback], region: footer)[feedback] {
                XCTAssertEqual(label.midY, initialFooter.midY, accuracy: 2, stage)
            } else { XCTFail("Footer: \(stage)") }
            XCTAssertEqual(try dividerPixels(), initialDivider, "Footer divider: \(stage)")
            try capture(stage)
        }

        try capture("idle")
        let chosen = "/Owned samples/Selected folder"
        store.liveScan.firstScanLocation = .verified(path: chosen, identity: "chosen-identity")
        store.liveScan.command = .starting(.full, root: chosen)
        try check("Starting full scan", stage: "starting")
        store.accept(status(running: true))
        store.liveScan.command = .idle
        store.progress = .init(files: 340, phase: "walking")
        host.layoutSubtreeIfNeeded()
        let until = ProcessInfo.processInfo.systemUptime + 4
        var names: [String: CGRect] = [:]
        while names["Recordings"] == nil && ProcessInfo.processInfo.systemUptime < until {
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            names = try RenderedViewText.frames(in: host, labels: ["Live folders", "Recordings", "Example folder"],
                region: CGRect(x: 655, y: 130, width: 525, height: 490))
        }
        XCTAssertNotNil(names["Live folders"])
        XCTAssertNotNil(names["Recordings"])
        XCTAssertNil(names["Example folder"])
        try check("340 files", action: "Stop scan", stage: "walking")
        store.progress = .init(files: 340, phase: "analyzing")
        try check("Preparing your results", action: "Stop scan", stage: "analyzing")
        store.liveScan.command = .stopping
        try check("Stopping scan", stage: "stopping")
        store.liveScan.stopRequested = true
        store.accept(status())
        store.liveScan.command = .idle
        try check("Scan stopped", action: "Start scan", stage: "stopped")
        let kept = try RenderedViewText.frames(in: host, labels: ["Selected folder"], region: welcome)
        XCTAssertNotNil(kept["Selected folder"])
        XCTAssertNil(store.status?.last)

        store.sectionHoldNanoseconds = 8_000_000_000
        store.accept(status(last: .init(id: "first", time: "2026-11-18T05:50:00Z", root: "/Owned samples", used: 400, free: 600, files: 340)))
        host.layoutSubtreeIfNeeded()
        let finishing = try RenderedViewText.frames(in: host,
            labels: [heading, "Preparing your results", "Finishing", "Start scan"], region: welcome)
        XCTAssertNotNil(finishing["Preparing your results"])
        XCTAssertEqual(try XCTUnwrap(finishing["Finishing"]).midY, initialAction.midY, accuracy: 2)
        XCTAssertNil(finishing["Start scan"])
        XCTAssertEqual(try RenderedHeadingPixels.topEdges(in: host, headings: [initialHeading]).first, headingTop)
        try capture("finishing")
        let meter = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? ScanMeterView }.first)
        let fill = try XCTUnwrap(meter.layer?.sublayers?.first)
        XCTAssertEqual(fill.bounds.width, meter.bounds.width, accuracy: 0.5)
        XCTAssertNil(fill.animationKeys())
        store.overviewReads = Dictionary(uniqueKeysWithValues: OverviewReadPart.allCases.map { ($0, .ready) })
        host.layoutSubtreeIfNeeded()
        let deadline = ProcessInfo.processInfo.systemUptime + 1
        while meter.window != nil && ProcessInfo.processInfo.systemUptime < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
            host.layoutSubtreeIfNeeded()
        }
        XCTAssertNil(meter.window)
        let saved = try RenderedViewText.frames(in: host, labels: [heading, "What is taking up space"])
        XCTAssertNil(saved[heading])
        XCTAssertNotNil(saved["What is taking up space"])
        await store.stop()
        await transport.unregister(token)
    }

    private func status(running: Bool = false, last: Meta? = nil) -> Status {
        Status(version: "1.0.0", scan: .init(running: running, root: running ? "/Owned samples" : nil),
               last: last, defaultRoot: "/Owned samples", fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: false)
    }
}
