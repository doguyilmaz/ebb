import Foundation

enum TreemapLayout {
    static func rectangles(weights: [Double], in bounds: CGRect) -> [CGRect] {
        guard !weights.isEmpty else { return [] }
        guard weights.count > 1 else { return [bounds] }
        let total = weights.reduce(0, +)
        guard total > 0 else { return Array(repeating: .zero, count: weights.count) }
        var split = 1
        var accumulated = weights[0]
        while split < weights.count - 1 && abs(accumulated + weights[split] - total / 2) < abs(accumulated - total / 2) {
            accumulated += weights[split]
            split += 1
        }
        let fraction = accumulated / total
        let first: CGRect
        let second: CGRect
        if bounds.width >= bounds.height {
            first = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width * fraction, height: bounds.height)
            second = CGRect(x: first.maxX, y: bounds.minY, width: bounds.width - first.width, height: bounds.height)
        } else {
            first = CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: bounds.height * fraction)
            second = CGRect(x: bounds.minX, y: first.maxY, width: bounds.width, height: bounds.height - first.height)
        }
        return rectangles(weights: Array(weights[..<split]), in: first)
            + rectangles(weights: Array(weights[split...]), in: second)
    }
}
