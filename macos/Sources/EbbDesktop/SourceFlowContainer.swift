import AppKit
import EbbCore

final class SourceFlowContainer: NSView {
    let canvas = SourceFlowNSView()
    let scroll = NativeFileScrollView()
    let bottomFade = ScrollBottomFadeView(color: EbbTheme.nativePaper)
    override var isFlipped: Bool { true }
    override init(frame frameRect: NSRect) {
        super.init(frame:frameRect)
        scroll.drawsBackground = false; scroll.borderType = .noBorder; scroll.automaticallyAdjustsContentInsets = false
        scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay; scroll.verticalScroller?.controlSize = .small
        scroll.documentView = canvas; addSubview(scroll); addSubview(bottomFade)
        bottomFade.attach(to: scroll) { [weak canvas] in canvas?.geometry?.nodes.map(\.rect.maxY).max() }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override func layout() {
        let previous=canvas.geometry,position=scroll.retainedPosition,builds=canvas.geometryBuilds
        super.layout(); scroll.frame = bounds; scroll.layoutSubtreeIfNeeded()
        let height = canvas.graph.map(SourceFlowLayout.minimumHeight) ?? 420
        canvas.frame = CGRect(x:0,y:0,width:max(0,scroll.contentSize.width-14),height:max(scroll.contentSize.height,height))
        canvas.layoutSubtreeIfNeeded()
        if canvas.geometryBuilds != builds, let previous {
            let anchor=previous.nodes.filter{$0.rect.minY<=position}.max{a,b in a.rect.minY==b.rect.minY ? a.id>b.id : a.rect.minY<b.rect.minY}
            let retained=anchor.flatMap { old in canvas.geometry?.nodes.first{$0.id==old.id}.map{$0.rect.minY+position-old.rect.minY} } ?? position
            scroll.restore(to:retained);scroll.layoutSubtreeIfNeeded()
        }
        let fadeHeight = min(bounds.height, ScrollBottomFadeView.height)
        bottomFade.frame = CGRect(x: 0, y: max(0, bounds.height - fadeHeight), width: max(0, bounds.width - ScrollBottomFadeView.trailingGutter), height: fadeHeight)
        bottomFade.updateVisibility()
    }
}
