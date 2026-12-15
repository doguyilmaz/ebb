import AppKit

/// The foot of each stream is proportional to bytes. The far end aligns with
/// its row, keeping even a tiny folder easy to select.
enum OverviewFlow {
    static let header: CGFloat = 30
    static func step(height: CGFloat, count: Int, flow: Bool) -> CGFloat {
        flow ? min(100, max(62, (height - header - 18) / CGFloat(max(1, count)))) : 62
    }

    static func listTop(height: CGFloat, count: Int, flow: Bool = false) -> CGFloat {
        (height - header - CGFloat(count) * step(height: height, count: count, flow: flow)) / 2
    }

    static func topLevel(_ config: DiskMapConfiguration) -> [DiskChartPart] {
        let children = config.root.children ?? []
        let total = max(Double(config.root.alloc), children.reduce(0.0) { $0 + Double($1.alloc) })
        guard total > 0 else { return [] }
        let prefix = config.base.hasSuffix("/") ? config.base : config.base + "/"
        var result: [DiskChartPart] = []
        var angle = -Double.pi / 2
        for (slot, child) in children.enumerated() where child.alloc > 0 {
            let start = angle
            angle += 2 * .pi * Double(child.alloc) / total
            let color = config.overviewSlots.indices.contains(slot) ? config.overviewSlots[slot] : slot
            result.append(DiskChartPart(node: child, path: prefix + child.name, start: start, end: angle,
                                        depth: 1, colorIndex: color, siblingIndex: slot))
        }
        return result
    }

    static func largest(_ config: DiskMapConfiguration) -> [DiskChartPart] {
        var result: [DiskChartPart] = []
        for part in topLevel(config) where config.overviewSlots.isEmpty || !part.node.isMapSummary {
            let rank = result.firstIndex { $0.node.alloc < part.node.alloc } ?? result.count
            guard rank < 5 else { continue }
            result.insert(part, at: rank)
            if result.count > 5 { result.removeLast() }
        }
        return result
    }

    static func streams(_ config: DiskMapConfiguration, size: CGSize) -> [Stream] {
        let parts = largest(config)
        let bytes = parts.reduce(0.0) { $0 + Double($1.node.alloc) }
        guard !parts.isEmpty, size.width >= 100, listTop(height: size.height, count: parts.count) >= 0 else { return [] }
        let step = step(height: size.height, count: parts.count, flow: true)
        let top = listTop(height: size.height, count: parts.count, flow: true) + header
        let bottom = size.height - 12
        let right = size.width - 2
        let width = size.width * 0.78 - CGFloat(parts.count - 1) * 6
        var x: CGFloat = 8
        return parts.enumerated().map { index, part in
            let y = top + (CGFloat(index) + 0.5) * step
            let span = width * Double(part.node.alloc) / bytes
            let half = min(step * 0.31, 4 + span * 0.16)
            let frame = CGRect(x: x, y: y - half, width: right - x, height: bottom - y + half)
            x += span + 6
            return Stream(part: part, frame: frame, span: span, endHeight: half * 2)
        }
    }

    struct Stream {
        let part: DiskChartPart
        let frame: CGRect
        let span: CGFloat
        let endHeight: CGFloat

        var region: DiskMapRegion {
            DiskMapRegion(part: part, shape: band(0, 1), labelRect: .zero, showsSize: false)
        }

        private func edge(_ position: CGFloat, into path: CGMutablePath, reverse: Bool) {
            let x = frame.minX + span * position
            let y = frame.minY + endHeight * position
            let foot = CGPoint(x: x, y: frame.maxY)
            let tip = CGPoint(x: frame.maxX, y: y)
            let start = CGPoint(x: x, y: frame.maxY + (y - frame.maxY) * 0.62)
            let end = CGPoint(x: x + (frame.maxX - x) * 0.34, y: y)
            if reverse {
                path.addLine(to: tip)
                path.addCurve(to: foot, control1: end, control2: start)
            } else {
                path.move(to: foot)
                path.addCurve(to: tip, control1: start, control2: end)
            }
        }

        private func band(_ from: CGFloat, _ to: CGFloat) -> CGPath {
            let path = CGMutablePath()
            edge(from, into: path, reverse: false)
            edge(to, into: path, reverse: true)
            path.closeSubpath()
            return path
        }

        // Subdivisions mark recorded child sizes, without adding a hit target per file.
        func detail(scale: CGFloat) -> CALayer {
            let detail = CALayer()
            func add(_ path: CGPath, color: NSColor, stroke: Bool = false) {
                let layer = CAShapeLayer()
                layer.contentsScale = scale
                layer.path = path
                if stroke {
                    layer.fillColor = nil
                    layer.strokeColor = color.cgColor
                    layer.lineWidth = 1
                } else { layer.fillColor = color.cgColor }
                detail.addSublayer(layer)
            }
            add(band(0, 0.13), color: .white.withAlphaComponent(0.16))
            add(band(0.64, 1), color: .black.withAlphaComponent(0.08))
            add(band(0.84, 1), color: .black.withAlphaComponent(0.10))
            let node = part.node
            if let children = node.children, children.count > 1 {
                let seams = CGMutablePath()
                let spacing = max(0.04, 2 / min(span, endHeight))
                var previous: CGFloat = 0
                var offset: CGFloat = 0
                for child in children {
                    offset += CGFloat(child.alloc) / CGFloat(node.alloc)
                    if offset > 1 - spacing { break }
                    if offset - previous < spacing { continue }
                    edge(offset, into: seams, reverse: false)
                    previous = offset
                }
                add(seams, color: .black.withAlphaComponent(0.26), stroke: true)
            }
            return detail
        }
    }
}
