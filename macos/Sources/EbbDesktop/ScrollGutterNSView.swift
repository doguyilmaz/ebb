import AppKit

final class ScrollGutterNSView: NSView {
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); configureScrollView() }
    override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); configureScrollView() }

    func configureScrollView() {
        var parent = superview
        while let current = parent {
            if let scroll = current as? NSScrollView {
                if scroll.scrollerStyle != .legacy { scroll.scrollerStyle = .legacy }
                if !scroll.hasVerticalScroller { scroll.hasVerticalScroller = true }
                if scroll.autohidesScrollers { scroll.autohidesScrollers = false }
                scroll.horizontalScrollElasticity = .none
                scroll.drawsBackground = false
                return
            }
            parent = current.superview
        }
    }
}
