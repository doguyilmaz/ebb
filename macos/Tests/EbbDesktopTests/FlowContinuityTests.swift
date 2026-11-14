import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

final class FlowContinuityTests: XCTestCase {
    private func graph(swapped: Bool) throws -> SourceGraph {
        let a = swapped ? 40 : 60, b = swapped ? 60 : 40
        let json = """
        {"total":100,"nodes":[{"id":"p:A","label":"A","column":0,"bytes":\(a)},{"id":"p:B","label":"B","column":0,"bytes":\(b)},{"id":"o:A","label":"A","column":1,"bytes":\(a)},{"id":"o:B","label":"B","column":1,"bytes":\(b)},{"id":"k:all","label":"all","column":2,"bytes":100}],"links":[{"from":"p:A","to":"o:A","bytes":\(a)},{"from":"p:B","to":"o:B","bytes":\(b)},{"from":"o:A","to":"k:all","bytes":\(a)},{"from":"o:B","to":"k:all","bytes":\(b)}]}
        """
        return try JSONDecoder().decode(SourceGraph.self, from: Data(json.utf8))
    }
    func testGroupColorsSurviveAChangeInSizeOrder() throws {
        let first = SourceFlowLayout(graph: try graph(swapped: false), size: CGSize(width: 900, height: 500))
        let second = SourceFlowLayout(graph: try graph(swapped: true), size: CGSize(width: 900, height: 500))
        for node in first.nodes { XCTAssertEqual(node.colorIndex, second.nodes.first { $0.id == node.id }?.colorIndex, node.id) }
        for ribbon in first.ribbons { XCTAssertEqual(ribbon.colorIndex, second.ribbons.first { $0.id == ribbon.id }?.colorIndex, ribbon.id) }
    }
    func testBothSidesOfAnOwnerUseTheSameFlowColor() throws {
        let layout = SourceFlowLayout(graph: try graph(swapped: false), size: CGSize(width: 900, height: 500))
        for owner in ["o:A", "o:B"] {
            let incoming = try XCTUnwrap(layout.ribbons.first { $0.to == owner })
            let outgoing = try XCTUnwrap(layout.ribbons.first { $0.from == owner })
            XCTAssertEqual(incoming.colorIndex, outgoing.colorIndex)
        }
    }
}
