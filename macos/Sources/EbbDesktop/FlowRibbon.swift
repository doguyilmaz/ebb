import SwiftUI

struct FlowRibbon: Identifiable {
    let from: String
    let to: String
    let path: Path
    let bytes: UInt64
    let thickness: CGFloat
    let start: CGPoint
    let end: CGPoint
    let colorIndex: Int
    var id: String { from + "→" + to }
}
