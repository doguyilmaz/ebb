import Foundation

struct TreemapTile: Identifiable {
    let part: DiskChartPart
    let rect: CGRect
    var hasChildren: Bool
    var id: String { part.id }
}
