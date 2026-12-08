import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

final class FlowLayoutTests: XCTestCase {
    func testRibbonsConserveByteProportionsAtEachNode() throws {
        let json = #"{"total":100,"nodes":[{"id":"a","label":"A","column":0,"bytes":60},{"id":"b","label":"B","column":0,"bytes":40},{"id":"owner","label":"Owner","column":1,"bytes":100},{"id":"kind","label":"Kind","column":2,"bytes":100}],"links":[{"from":"a","to":"owner","bytes":60},{"from":"b","to":"owner","bytes":40},{"from":"owner","to":"kind","bytes":100}]}"#
        let graph = try JSONDecoder().decode(SourceGraph.self, from: Data(json.utf8))
        let layout = SourceFlowLayout(graph: graph, size: CGSize(width: 900, height: 430))
        XCTAssertEqual(layout.ribbons.count, 3)
        let owner = try XCTUnwrap(layout.nodes.first { $0.id == "owner" })
        let incoming = layout.ribbons.filter { $0.to == "owner" }.reduce(CGFloat(0)) { $0 + $1.thickness }
        let outgoing = layout.ribbons.filter { $0.from == "owner" }.reduce(CGFloat(0)) { $0 + $1.thickness }
        XCTAssertEqual(incoming, owner.flowHeight, accuracy: 0.001)
        XCTAssertEqual(outgoing, owner.flowHeight, accuracy: 0.001)
        XCTAssertTrue(layout.nodes.allSatisfy { $0.rect.minY >= 0 && $0.rect.maxY <= 430 })
        let fromA = try XCTUnwrap(layout.ribbons.first { $0.from == "a" })
        let fromB = try XCTUnwrap(layout.ribbons.first { $0.from == "b" })
        XCTAssertEqual(fromA.thickness / fromB.thickness, 1.5, accuracy: 0.001)
    }
}
