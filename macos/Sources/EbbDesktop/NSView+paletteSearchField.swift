import AppKit

extension NSView {
    func paletteSearchField() -> NSSearchField? {
        if let field = self as? NSSearchField { return field }
        for child in subviews { if let field = child.paletteSearchField() { return field } }
        return nil
    }
}
