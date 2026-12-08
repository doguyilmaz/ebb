import AppKit
import CoreText

struct DiskMapFileLabels {
    private static let capacity = 1024

    private struct Key: Hashable {
        let name: String
        let width: CGFloat
        let font: NSFont
    }

    private var fitted: [Key: String] = [:]

    mutating func label(_ name: String, width: CGFloat, font: NSFont) -> String {
        let width = floor(width)
        let key = Key(name: name, width: width, font: font)
        if let cached = fitted[key] { return cached }
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        func measure(_ text: String) -> CGFloat {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            return CTLineGetTypographicBounds(line, nil, nil, nil)
        }
        let label = measure(name) <= width ? name : abbreviate(name, width: width, measure: measure)
        if fitted.count == Self.capacity { fitted.removeAll(keepingCapacity: true) }
        fitted[key] = label
        return label
    }

    private func abbreviate(_ name: String, width: CGFloat, measure: (String) -> CGFloat) -> String {
        let ellipsis = "…"
        guard measure(ellipsis) <= width else { return "" }
        let dot = name.lastIndex(of: ".").flatMap { index in
            index == name.startIndex || name.index(after: index) == name.endIndex ? nil : index
        }
        let stem = dot.map { name[..<$0] } ?? name[...]
        let suffix = dot.map { String(name[$0...]) } ?? ""
        let characters = Array(stem)
        let shortTail = String(characters.suffix(2))
        let fileExtension = measure(ellipsis + shortTail + suffix) <= width ? suffix : ""

        // Keep room for the stem's final characters before using the remaining
        // space for its beginning. Remove whole Swift Characters.
        let tailBudget = min(width, max(width * 0.66, measure(ellipsis + shortTail + fileExtension)))
        let tailCount = fittingCount(maximum: characters.count) {
            measure(ellipsis + String(characters.suffix($0)) + fileExtension) <= tailBudget
        }
        let tail = ellipsis + String(characters.suffix(tailCount)) + fileExtension
        let headCount = fittingCount(maximum: max(0, characters.count - tailCount - 1)) {
            measure(String(characters.prefix($0)) + tail) <= width
        }
        return String(characters.prefix(headCount)) + tail
    }

    private func fittingCount(maximum: Int, fits: (Int) -> Bool) -> Int {
        var low = 0
        var high = maximum
        while low < high {
            let middle = low + (high - low + 1) / 2
            if fits(middle) { low = middle }
            else { high = middle - 1 }
        }
        return low
    }
}
