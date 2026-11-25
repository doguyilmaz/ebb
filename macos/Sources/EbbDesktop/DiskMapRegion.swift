import CoreGraphics

struct DiskMapRegion {
    let part: DiskChartPart
    let shape: CGPath
    let labelRect: CGRect
    let showsSize: Bool
    let isBranch: Bool
    let rotation: CGFloat
    let shapeBounds: CGRect

    init(part: DiskChartPart, shape: CGPath, labelRect: CGRect, showsSize: Bool, rotation: CGFloat = 0, isBranch: Bool = false) {
        self.part = part; self.shape = shape; self.labelRect = labelRect
        self.isBranch = isBranch
        self.showsSize = showsSize; self.rotation = rotation; shapeBounds = shape.boundingBoxOfPath
    }
    func contains(_ point: CGPoint) -> Bool {
        // Inclusive edges retain CGPath's own boundary decision.
        guard point.x >= shapeBounds.minX, point.x <= shapeBounds.maxX,
              point.y >= shapeBounds.minY, point.y <= shapeBounds.maxY else { return false }
        return shape.contains(point)
    }
}
