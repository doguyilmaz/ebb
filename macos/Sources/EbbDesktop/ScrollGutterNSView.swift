import AppKit

final class ScrollGutterNSView: NSView {
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); configureScrollView() }
    override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview(); configureScrollView() }

    func configureScrollView() {
        var parent = superview
        var levels = 0
        while let current = parent {
            if let scroll = current as? NSScrollView {
                configure(scroll)
                return
            }
            let descendants = scrollViews(in: current)
            if !descendants.isEmpty { descendants.forEach(configure); return }
            levels += 1
            if levels >= 6 { return }
            parent = current.superview
        }
    }

    private func configure(_ scroll: NSScrollView) {
        if scroll.scrollerStyle != .overlay { scroll.scrollerStyle = .overlay }
        if !scroll.hasVerticalScroller { scroll.hasVerticalScroller = true }
        if !scroll.autohidesScrollers { scroll.autohidesScrollers = true }
        scroll.verticalScroller?.controlSize = .small
        scroll.horizontalScrollElasticity = .none
        scroll.drawsBackground = false
    }

    private func scrollViews(in view: NSView) -> [NSScrollView] {
        if let scroll = view as? NSScrollView { return [scroll] }
        return view.subviews.flatMap { scrollViews(in: $0) }
    }
}
