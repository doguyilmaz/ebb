import AppKit
import XCTest
@testable import EbbDesktop

/// Synchronous component work only: these timings exclude display/compositor frames.
@MainActor
final class DiskMapResponseMeasurements: XCTestCase {
    func testDenseMapResponseWork() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let configuration = try DenseDiskMapFixture.configuration(mode: mode)
            let view = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            view.configure(configuration); view.layoutSubtreeIfNeeded()
            defer { view.detach() }
            let builds = view.geometryBuilds
            var checksum = 0
            try sample("highlight", mode: mode, count: 600) { index in
                view.highlight(index % view.regions.count, controlsCursor: false)
                checksum += view.hovered ?? 0
            }
            let actions = view.regions.filter { $0.part.node.kind < 3 }.map {
                DiskMapAction(generation: view.generation, item: $0.part.hoverItem)
            }
            var actionChecksum = 0
            view.open = { actionChecksum += $0.utf8.count }
            view.inspect = view.open
            try sample("mapAction", mode: mode, count: 2_000) { index in
                view.perform(actions[index % actions.count], keyboard: false)
            }
            XCTAssertGreaterThan(actionChecksum, 0)
            XCTAssertEqual(view.geometryBuilds, builds)
            try sample("byteLabel", mode: mode, count: 600) { index in
                checksum += DiskFormat.bytes(UInt64(index + 1) * 1_234_567).count
            }
            let folder = try XCTUnwrap(configuration.root.children?.last)
            let child = DiskMapConfiguration(root: folder, base: configuration.base + "/" + folder.name, mode: mode, unique: false, age: false, now: 0, canGoUp: true, reduceMotion: true)
            try sample("folderRoundTrip", mode: mode, count: 30) { _ in
                view.configure(child); view.layoutSubtreeIfNeeded()
                view.configure(configuration); view.layoutSubtreeIfNeeded()
                checksum += view.regions.count
            }
            XCTAssertGreaterThan(checksum, 0)
        }
    }

    private func sample(_ operation: String, mode: ExplorerMode, count: Int, work: (Int) -> Void) throws {
        for index in 0..<20 { work(index) }
        var samples: [UInt64] = []
        for index in 0..<count {
            let start = DispatchTime.now().uptimeNanoseconds
            work(index)
            samples.append(DispatchTime.now().uptimeNanoseconds - start)
        }
        samples.sort()
        let report: [String: Any] = ["operation": operation, "mode": mode.rawValue, "samples": count,
            "medianMicroseconds": Double(samples[count / 2]) / 1_000,
            "p95Microseconds": Double(samples[Int(Double(count) * 0.95)]) / 1_000,
            "livePointerOrFrameBenchmark": false]
        print("DISK_MAP_RESPONSE " + String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]), as: UTF8.self))
    }
}
