import EbbCore
import Foundation

struct FlowNodePlacement: Identifiable {
    let node: SourceNode
    let rect: CGRect
    let labelRect: CGRect
    let barRect: CGRect
    let flowHeight: CGFloat
    let colorIndex: Int
    var id: String { node.id }
    var flowY: CGFloat { barRect.minY }
}
