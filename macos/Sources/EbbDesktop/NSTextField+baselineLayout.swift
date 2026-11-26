import AppKit

extension NSTextField {
    func singleLineWidth(for text: String? = nil) -> CGFloat {
        // Truncating fields need room for the full text and AppKit's horizontal insets.
        ceil(((text ?? stringValue) as NSString).size(withAttributes: [.font: font ?? .systemFont(ofSize: 12)]).width) + 6
    }

    func place(x: CGFloat, baseline: CGFloat, width: CGFloat, height: CGFloat) {
        let ascender = font.map { round($0.ascender) } ?? 12
        frame = CGRect(x: x, y: baseline + ascender - height, width: width, height: height)
    }
}
