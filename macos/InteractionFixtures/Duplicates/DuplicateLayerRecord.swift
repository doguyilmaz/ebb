import AppKit
import QuartzCore

@MainActor
enum DuplicateLayerRecord {
    static func describe(_ layer: CALayer, depth: Int = 0) -> [String: Any] {
        var result: [String: Any] = [
            "type": String(describing: type(of: layer)), "bounds": NSStringFromRect(layer.bounds),
            "frame": NSStringFromRect(layer.frame), "hidden": layer.isHidden, "opacity": layer.opacity,
            "masksToBounds": layer.masksToBounds, "contentsScale": layer.contentsScale,
            "contentsType": layer.contents.map { String(describing: type(of: $0)) } ?? "nil",
            "sublayers": (layer.sublayers ?? []).count,
            "position": NSStringFromPoint(layer.position), "anchorPoint": NSStringFromPoint(layer.anchorPoint),
            "animationKeys": layer.animationKeys() ?? []
        ]
        if let shape = layer as? CAShapeLayer, let path = shape.path { result["pathBounds"] = NSStringFromRect(path.boundingBox) }
        if depth < 40 {
            if let mask = layer.mask { result["mask"] = describe(mask, depth: depth + 1) }
            result["children"] = (layer.sublayers ?? []).map { describe($0, depth: depth + 1) }
        }
        return result
    }
}
