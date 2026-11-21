import AppKit
import SwiftUI

final class ScrollBottomFadeView: NSView {
    static let height: CGFloat = 24
    static let trailingGutter: CGFloat = 12

    private let color: NSColor
    private weak var observedScrollView: NSScrollView?
    private weak var observedClipView: NSClipView?
    private weak var observedDocumentView: NSView?
    private var bottomPadding: CGFloat = 0
    private var contentBottom: (() -> CGFloat?)?

    override var isFlipped: Bool { true }

    init(color: NSColor) {
        self.color = color
        super.init(frame: .zero)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit { NotificationCenter.default.removeObserver(self) }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    func attach(to scrollView: NSScrollView, bottomPadding: CGFloat = 0, contentBottom: (() -> CGFloat?)? = nil) {
        self.bottomPadding = bottomPadding
        self.contentBottom = contentBottom
        let clip = scrollView.contentView
        let doc = scrollView.documentView
        if observedScrollView !== scrollView || observedClipView !== clip || observedDocumentView !== doc {
            NotificationCenter.default.removeObserver(self)
            observedScrollView = scrollView
            observedClipView = clip
            observedDocumentView = doc
            clip.postsBoundsChangedNotifications = true
            clip.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(scrollGeometryChanged(_:)), name: NSView.boundsDidChangeNotification, object: clip)
            NotificationCenter.default.addObserver(self, selector: #selector(scrollGeometryChanged(_:)), name: NSView.frameDidChangeNotification, object: clip)
            if let doc {
                doc.postsFrameChangedNotifications = true
                NotificationCenter.default.addObserver(self, selector: #selector(scrollGeometryChanged(_:)), name: NSView.frameDidChangeNotification, object: doc)
            }
        }
        updateVisibility()
    }

    func updateVisibility() {
        guard let scroll = observedScrollView else {
            if !isHidden { isHidden = true }
            return
        }
        if scroll.documentView !== observedDocumentView {
            attach(to: scroll, bottomPadding: bottomPadding, contentBottom: contentBottom)
            return
        }
        guard let doc = scroll.documentView else {
            if !isHidden { isHidden = true }
            return
        }
        let visible = scroll.documentVisibleRect
        let remaining: CGFloat
        if let customBottom = contentBottom?() {
            remaining = customBottom - visible.maxY
        } else if doc.isFlipped {
            remaining = (doc.bounds.maxY - bottomPadding) - visible.maxY
        } else {
            remaining = visible.minY - (doc.bounds.minY + bottomPadding)
        }
        let shouldHide = remaining <= 1
        if isHidden != shouldHide {
            isHidden = shouldHide
            if !shouldHide { needsDisplay = true }
        }
    }

    @objc private func scrollGeometryChanged(_ notification: Notification) {
        updateVisibility()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, bounds.height > 0 else { return }
        let resolved = color.usingColorSpace(.sRGB) ?? color
        let colors = [
            resolved.withAlphaComponent(0).cgColor,
            resolved.withAlphaComponent(0.38).cgColor,
            resolved.withAlphaComponent(0.86).cgColor,
            resolved.withAlphaComponent(1).cgColor,
            resolved.withAlphaComponent(1).cgColor,
        ] as CFArray
        let locations: [CGFloat] = [0, 0.45, 0.80, 0.95, 1]
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) else { return }
        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: 0),
            end: CGPoint(x: 0, y: bounds.height),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }
}

final class ScrollBottomFadeHostView: NSView {
    let fade: ScrollBottomFadeView
    var bottomPadding: CGFloat

    override var isFlipped: Bool { true }

    init(color: NSColor, bottomPadding: CGFloat) {
        self.fade = ScrollBottomFadeView(color: color)
        self.bottomPadding = bottomPadding
        super.init(frame: .zero)
        addSubview(fade)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refresh()
    }

    override func layout() {
        super.layout()
        let fadeHeight = min(bounds.height, ScrollBottomFadeView.height)
        fade.frame = CGRect(
            x: 0,
            y: max(0, bounds.height - fadeHeight),
            width: max(0, bounds.width - ScrollBottomFadeView.trailingGutter),
            height: fadeHeight
        )
        refresh()
    }

    func refresh() {
        guard let scroll = findScrollView() else {
            fade.updateVisibility()
            return
        }
        fade.attach(to: scroll, bottomPadding: bottomPadding)
    }

    private func findScrollView() -> NSScrollView? {
        guard let root = window?.contentView ?? rootAncestor else { return nil }
        let target = convert(bounds, to: root)
        guard target.width > 1, target.height > 1 else { return nil }
        var best: (scroll: NSScrollView, delta: CGFloat)?
        func walk(_ view: NSView) {
            if view === self { return }
            if let scroll = view as? NSScrollView {
                let frame = scroll.convert(scroll.bounds, to: root)
                let delta = abs(frame.minX - target.minX)
                    + abs(frame.minY - target.minY)
                    + abs(frame.width - target.width)
                    + abs(frame.height - target.height)
                if delta < 12, best == nil || delta < best!.delta {
                    best = (scroll, delta)
                }
            }
            for subview in view.subviews { walk(subview) }
        }
        walk(root)
        return best?.scroll
    }

    private var rootAncestor: NSView? {
        var current = superview
        while let parent = current?.superview { current = parent }
        return current
    }
}

private struct ScrollBottomFadeHost: NSViewRepresentable {
    let color: NSColor
    let bottomPadding: CGFloat

    func makeNSView(context: Context) -> ScrollBottomFadeHostView {
        ScrollBottomFadeHostView(color: color, bottomPadding: bottomPadding)
    }

    func updateNSView(_ view: ScrollBottomFadeHostView, context: Context) {
        view.bottomPadding = bottomPadding
        view.refresh()
    }
}

private struct ScrollBottomFadeModifier: ViewModifier {
    let color: NSColor
    let bottomPadding: CGFloat

    func body(content: Content) -> some View {
        content.overlay {
            ScrollBottomFadeHost(color: color, bottomPadding: bottomPadding)
                .allowsHitTesting(false)
        }
    }
}

extension View {
    func scrollBottomFade(color: NSColor, bottomPadding: CGFloat = 0) -> some View {
        modifier(ScrollBottomFadeModifier(color: color, bottomPadding: bottomPadding))
    }
}
