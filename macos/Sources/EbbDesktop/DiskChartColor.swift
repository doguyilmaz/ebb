import SwiftUI

enum DiskChartColor {
    static func fill(_ part: DiskChartPart, age: Bool, now: Double) -> Color {
        guard part.node.kind < 3 else { return EbbTheme.control }
        if age {
            guard let modified = part.node.modified, modified > 0 else { return EbbTheme.control }
            let days = (now - Double(modified)) / 86_400
            let bucket = [1.0, 7, 30, 90, 365].filter { days >= $0 }.count
            return EbbTheme.tide.opacity(0.22 + 0.78 * Double(bucket) / 5)
        }
        return EbbTheme.palette[part.colorIndex % 8].opacity(max(0.45, 1 - Double(part.depth - 1) * 0.15))
    }
}
