import CoreGraphics

struct DiskMapRegion {
    let part: DiskChartPart
    let shape: CGPath
    let labelRect: CGRect
    let showsSize: Bool
    var rotation: CGFloat = 0
}
