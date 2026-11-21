import AppKit

extension NSTextField {
    func place(x: CGFloat, baseline: CGFloat, width: CGFloat, height: CGFloat) {
        let ascender = font.map { round($0.ascender) } ?? 12
        frame = CGRect(x: x, y: baseline + ascender - height, width: width, height: height)
    }
}
