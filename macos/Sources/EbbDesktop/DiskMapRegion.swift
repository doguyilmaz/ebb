import CoreGraphics

struct DiskMapRegion {
    let part: DiskChartPart
    let shape: CGPath
    let labelRect: CGRect
    let showsSize: Bool
    let isBranch: Bool
    let rotation: CGFloat
    let shapeBounds: CGRect
    let columnGaps: [CGRect]

    init(part: DiskChartPart, shape: CGPath, labelRect: CGRect, showsSize: Bool, rotation: CGFloat = 0, isBranch: Bool = false,
         columnGaps: [CGRect] = []) {
        self.part = part; self.shape = shape; self.labelRect = labelRect
        self.isBranch = isBranch
        self.columnGaps = columnGaps
        self.showsSize = showsSize; self.rotation = rotation; shapeBounds = shape.boundingBoxOfPath
    }
    func contains(_ point: CGPoint) -> Bool {
        // Inclusive edges retain CGPath's own boundary decision.
        guard point.x >= shapeBounds.minX, point.x <= shapeBounds.maxX,
              point.y >= shapeBounds.minY, point.y <= shapeBounds.maxY else { return false }
        return shape.contains(point)
    }
}

struct DiskMapHitIndex {
    private static let bandCount = 16
    private let height: CGFloat
    private let bands: [[Int]]

    init(_ regions: [DiskMapRegion] = [], height: CGFloat = 0) {
        self.height = height
        guard regions.count >= 32, height.isFinite, height > 0 else {
            bands = []
            return
        }
        var bands = Array(repeating: [Int](), count: Self.bandCount)
        for index in regions.indices {
            let bounds = regions[index].shapeBounds
            guard !bounds.isNull else { continue }
            let first = Self.band(at: bounds.minY, height: height)
            let last = Self.band(at: bounds.maxY, height: height)
            for band in first...last { bands[band].append(index) }
        }
        self.bands = bands
    }

    func region(at point: CGPoint, in regions: [DiskMapRegion]) -> Int? {
        if bands.isEmpty {
            return regions.indices.reversed().first { regions[$0].contains(point) }
        }
        // Use exact path containment and keep overlapping regions front-to-back.
        let band = Self.band(at: point.y, height: height)
        return bands[band].reversed().first { regions[$0].contains(point) }
    }

    private static func band(at y: CGFloat, height: CGFloat) -> Int {
        let fraction = min(max(y / height, 0), 1)
        return min(Int(fraction * CGFloat(bandCount)), bandCount - 1)
    }
}
