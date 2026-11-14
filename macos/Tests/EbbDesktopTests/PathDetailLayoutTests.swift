import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PathDetailLayoutTests: XCTestCase {
    func testAgeLoadingEmptyAndFailureReserveTheSameSpaceForContentBelow() throws {
        let empty = try JSONDecoder().decode(AgeDistribution.self, from: Data("{\"path\":\"/SampleDisk\",\"buckets\":[]}".utf8))
        for phase: PathAgePhase in [.loading, .loaded(empty), .failed("File ages could not be read. Try again.")] {
            let state = PathDetailState()
            state.ages = phase
            let host = NSHostingView(rootView: PathFolderAnalysis(state: state, client: nil, path: "/SampleDisk").frame(width: 440))
            XCTAssertEqual(host.fittingSize.height, 293, accuracy: 1, "Loading or retrying a graph must not move content below it")
        }
    }

    func testFileFolderLoadingAndErrorsKeepTheSameNativePanelBounds() throws {
        let file = FileItem(path: "/SampleDisk/Downloads/Setup.dmg", name: "Setup.dmg", kind: "file", alloc: 7_340_032, bytes: 7_340_032, files: 1, modified: 1_794_613_234)
        let longName = String(repeating: "Müşteri arşivi — 東京 ☾ ", count: 16) + ".zip"
        let longFile = FileItem(path: "/SampleDisk/Projects/" + longName, name: longName, kind: "file", alloc: .max, bytes: 0, files: 1, modified: 0, note: "Keep the original archive until the client confirms delivery.")
        let folder = FileItem(path: "/SampleDisk/Projects", name: "Projects", kind: "dir", alloc: 73_400_320, bytes: 60_000_000, files: 14_782, modified: 1_794_613_234)
        let finding = FindingView(id: "cache", ruleId: "cache", title: "App-generated files that can be rebuilt", category: "cache", safety: "regenerable", bytes: 4096, alloc: 4096, why: "This app recreates these files when needed.", impact: "The next launch can take longer.")
        let ageData = Data("{\"path\":\"/SampleDisk/Projects\",\"buckets\":[{\"label\":\"Last 24 hours\",\"days\":1,\"bytes\":4096},{\"label\":\"1–7 days\",\"days\":7,\"bytes\":50000000},{\"label\":\"1–4 weeks\",\"days\":30,\"bytes\":8000000},{\"label\":\"1–6 months\",\"days\":180,\"bytes\":4000000},{\"label\":\"6–12 months\",\"days\":365,\"bytes\":2000000},{\"label\":\"Over a year\",\"days\":0,\"bytes\":1000000}]}".utf8)
        let ages = try JSONDecoder().decode(AgeDistribution.self, from: ageData)
        let fixtures: [(String, PathDetailPhase, PathAgePhase)] = [
            ("file", .loaded(PathExplanation(item: file)), .idle),
            ("long-file", .loaded(PathExplanation(item: longFile)), .idle),
            ("folder", .loaded(PathExplanation(item: folder, findings: [finding], biggest: [file])), .loaded(ages)),
            ("age-error", .loaded(PathExplanation(item: folder)), .failed("The scan is no longer available. Run a new scan to read file ages.")),
            ("loading", .loading, .idle),
            ("error", .failed("This file is no longer in the scan. Check its location and scan again."), .idle),
            ("disconnected", .unavailable, .idle)
        ]
        for (fixture, phase, agePhase) in fixtures {
            for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                let state = PathDetailState()
                state.phase = phase; state.ages = agePhase
                let panel = PathDetailPanel(store: EbbStore(), state: state, path: phase.details?.item.path ?? file.path, dismiss: {}, retry: {})
                let host = NSHostingView(rootView: panel.environment(\.colorScheme, scheme).background(Color(nsColor: .windowBackgroundColor)))
                let size = host.fittingSize
                XCTAssertEqual(size.width, 740, accuracy: 1, fixture)
                XCTAssertEqual(size.height, 560, accuracy: 1, fixture)
                host.frame = CGRect(origin: .zero, size: size)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                window.contentView = host
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: rep)
                    let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                    try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("path-detail-\(fixture)-\(appearance).png"))
                }
            }
        }
    }
}
