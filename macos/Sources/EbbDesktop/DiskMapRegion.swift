import CoreGraphics

struct DiskMapRegion {
    let part: DiskChartPart
    let shape: CGPath
    let labelRect: CGRect
    let showsSize: Bool
    let isBranch: Bool
    let rotation: CGFloat
    private let hitBounds: CGRect

    init(part: DiskChartPart, shape: CGPath, labelRect: CGRect, showsSize: Bool, rotation: CGFloat = 0, isBranch: Bool = false) {
        self.part = part; self.shape = shape; self.labelRect = labelRect
        self.isBranch = isBranch
        self.showsSize = showsSize; self.rotation = rotation; hitBounds = shape.boundingBoxOfPath
    }
    func contains(_ point: CGPoint) -> Bool {
        // Inclusive edges retain CGPath's own boundary decision.
        guard point.x >= hitBounds.minX, point.x <= hitBounds.maxX,
              point.y >= hitBounds.minY, point.y <= hitBounds.maxY else { return false }
        return shape.contains(point)
    }
}
