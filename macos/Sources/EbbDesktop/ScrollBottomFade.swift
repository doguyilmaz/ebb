import AppKit
import SwiftUI

final class ScrollBottomFadeView: NSView {
    private static let height: CGFloat = 24
    private static let trailingGutter: CGFloat = 12

    private let color: NSColor
    private let bottomPadding: CGFloat
    private let contentBottom: (() -> CGFloat?)?
    private weak var scroll: NSScrollView?
    private weak var observedDocument: NSView?

    override var isFlipped: Bool { true }

    @discardableResult
    static func install(in scroll: NSScrollView, color: NSColor, bottomPadding: CGFloat = 0, contentBottom: (() -> CGFloat?)? = nil) -> ScrollBottomFadeView {
        if let existing = scroll.subviews.compactMap({ $0 as? ScrollBottomFadeView }).first { return existing }
        let fade = ScrollBottomFadeView(scroll: scroll, color: color, bottomPadding: bottomPadding, contentBottom: contentBottom)
        scroll.addSubview(fade)
        fade.update()
        return fade
    }

    private init(scroll: NSScrollView, color: NSColor, bottomPadding: CGFloat, contentBottom: (() -> CGFloat?)?) {
        self.scroll = scroll
        self.color = color
        self.bottomPadding = bottomPadding
        self.contentBottom = contentBottom
        super.init(frame: .zero)
        isHidden = true
        let clip = scroll.contentView
        clip.postsBoundsChangedNotifications = true
        clip.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(update), name: NSView.boundsDidChangeNotification, object: clip)
        NotificationCenter.default.addObserver(self, selector: #selector(update), name: NSView.frameDidChangeNotification, object: clip)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit { NotificationCenter.default.removeObserver(self) }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    @objc func update() {
        guard let scroll, let doc = scroll.documentView else { isHidden = true; return }
        let size = scroll.bounds.size
        let next = CGRect(x: 0, y: scroll.isFlipped ? max(0, size.height - Self.height) : 0, width: max(0, size.width - Self.trailingGutter), height: min(Self.height, size.height))
        if frame != next { frame = next }
        if doc !== observedDocument {
            if let old = observedDocument { NotificationCenter.default.removeObserver(self, name: NSView.frameDidChangeNotification, object: old) }
            doc.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(update), name: NSView.frameDidChangeNotification, object: doc)
            observedDocument = doc
        }
        let visible = scroll.documentVisibleRect
        let remaining: CGFloat
        if let bottom = contentBottom?() { remaining = bottom - visible.maxY }
        else if doc.isFlipped { remaining = doc.bounds.maxY - bottomPadding - visible.maxY }
        else { remaining = visible.minY - doc.bounds.minY - bottomPadding }
        let hide = remaining <= 1
        if isHidden != hide { isHidden = hide }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let resolved = color.usingColorSpace(.sRGB) ?? color
        let colors = [0, 0.38, 0.86, 1, 1].map { resolved.withAlphaComponent($0).cgColor } as CFArray
        let locations: [CGFloat] = [0, 0.45, 0.8, 0.95, 1]
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: locations) else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: bounds)
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: bounds.height), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
}

struct ScrollBottomFadeAnchor: NSViewRepresentable {
    let color: NSColor
    var bottomPadding: CGFloat = 0

    func makeNSView(context: Context) -> NSView { Anchor(color: color, bottomPadding: bottomPadding) }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Anchor: NSView {
        let color: NSColor
        let bottomPadding: CGFloat

        init(color: NSColor, bottomPadding: CGFloat) {
            self.color = color
            self.bottomPadding = bottomPadding
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            var parent = superview
            while let current = parent, !(current is NSScrollView) { parent = current.superview }
            if let scroll = parent as? NSScrollView { ScrollBottomFadeView.install(in: scroll, color: color, bottomPadding: bottomPadding) }
        }
    }
}
