import Foundation

struct TreemapTile: Identifiable {
    let part: DiskChartPart
    let rect: CGRect
    let hasChildren: Bool
    var id: String { part.id }
}
