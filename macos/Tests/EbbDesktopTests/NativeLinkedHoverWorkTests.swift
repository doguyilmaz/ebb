import AppKit
import XCTest
@testable import EbbDesktop

@MainActor
final class NativeLinkedHoverWorkTests: XCTestCase {
    func testDenseNativeHoverUpdatesConsumeResultsAndDoNotRebuildOrRepublishStationaryInput() throws {
        for mode in [ExplorerMode.sunburst, .treemap, .icicle] {
            let configuration = try DenseDiskMapFixture.configuration(mode: mode, reduceMotion: true)
            let state = DiskMapHoverState(); state.configure(root: configuration.root, base: configuration.base)
            let context = try XCTUnwrap(state.contextID(root: configuration.root, base: configuration.base))
            let map = DiskMapNSView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
            map.configure(configuration); map.connectHover(state); map.layoutSubtreeIfNeeded()
            let rows = try XCTUnwrap(configuration.root.children).map { node in
                let row = DiskMapRowHighlightView(frame: CGRect(x: 0, y: 0, width: 300, height: 72))
                row.configure(item: .init(node: node, path: configuration.base + "/" + node.name), state: state, context: context, selected: false, color: .systemBlue, enabled: true)
                return row
            }
            let row = try XCTUnwrap(rows.first); row.beginHover()
            let publications = state.publications, builds = map.geometryBuilds
            var checksum = 0
            for _ in 0..<1000 { row.beginHover(); checksum &+= (map.hovered ?? -1) + 1 }
            XCTAssertEqual(state.publications, publications); XCTAssertEqual(map.geometryBuilds, builds)
            let stationaryPublications = state.publications - publications
            row.endHover()
            var previous: DiskMapRowHighlightView?, times: [UInt64] = []
            for index in 0..<1000 {
                let next = rows[index % rows.count]
                let start = DispatchTime.now().uptimeNanoseconds
                previous?.endHover(); next.beginHover()
                times.append(DispatchTime.now().uptimeNanoseconds - start)
                previous = next; checksum &+= (map.hovered ?? -1) + 1
            }
            times.sort()
            print("NATIVE_LINKED_HOVER " + String(decoding: try JSONSerialization.data(withJSONObject: ["mode":mode.rawValue,"regions":map.regions.count,"rows":rows.count,"transitions":times.count,"medianMicroseconds":Double(times[500])/1000,"p95Microseconds":Double(times[950])/1000,"checksum":checksum,"geometryBuilds":map.geometryBuilds-builds,"stationaryPublications":stationaryPublications,"reduceMotion":true,"liveInputOrFPS":false],options:[.sortedKeys]),as:UTF8.self))
            XCTAssertGreaterThan(checksum, 0); XCTAssertEqual(map.geometryBuilds, builds)
            previous?.endHover(); for row in rows { row.detach() }; map.detach()
            XCTAssertEqual(state.retainedReceiverCount(), 0)
        }
    }
}
