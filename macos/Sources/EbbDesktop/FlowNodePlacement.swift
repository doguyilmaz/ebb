import EbbCore
import Foundation

struct FlowNodePlacement: Identifiable {
    let node: SourceNode
    let rect: CGRect
    let flowHeight: CGFloat
    let colorIndex: Int
    var id: String { node.id }
    var flowY: CGFloat { rect.minY + 48 }
    var labelRect: CGRect { CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 42) }
    var barRect: CGRect { CGRect(x: rect.midX-6, y: flowY, width: 12, height: flowHeight) }
}
