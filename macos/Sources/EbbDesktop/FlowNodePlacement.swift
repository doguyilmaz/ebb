import EbbCore
import Foundation

struct FlowNodePlacement: Identifiable {
    let node: SourceNode
    let rect: CGRect
    let flowHeight: CGFloat
    let colorIndex: Int
    var id: String { node.id }
    var flowY: CGFloat { rect.midY - flowHeight / 2 }
}
