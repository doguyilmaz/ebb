import AppKit
import EbbCore

final class SourceFlowNSView: NSView {
    var select: (String?) -> Void = { _ in }
    var open: (String) -> Void = { _ in }
    private(set) var graph: SourceGraph?
    private(set) var geometry: SourceFlowLayout?
    private(set) var geometryBuilds = 0
    private(set) var generation = UUID()
    private(set) var hoveredID: String?
    private(set) var selectedID: String?
    private var geometrySize = CGSize.zero
    private var modelChanged = true
    private var tracking: NSTrackingArea?
    private var interactive = true
    private var detached = false
    var ribbonGradients: [Int:CGGradient] = [:]
    override init(frame frameRect: NSRect) { super.init(frame:frameRect); focusRingType = .none }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { interactive && !detached }

    func configure(graph: SourceGraph, selected: String?, interactive: Bool) {
        guard !detached else { return }
        if self.graph != graph { self.graph = graph; modelChanged = true; hoveredID = nil; generation = UUID(); needsLayout = true }
        if self.interactive != interactive { self.interactive = interactive; generation = UUID(); needsLayout = true }
        if selectedID != selected { selectedID = selected; rebuildAccessibility(); needsDisplay = true }
    }
    override func layout() {
        super.layout()
        guard !detached, let graph else { return }
        if modelChanged || geometrySize != bounds.size {
            geometry = SourceFlowLayout(graph: graph,size:bounds.size); geometrySize = bounds.size; modelChanged = false; geometryBuilds += 1
            rebuildAccessibility(); needsDisplay = true
        } else { rebuildAccessibility() }
    }
    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect:.zero, options:[.inVisibleRect,.activeInKeyWindow,.mouseMoved,.mouseEnteredAndExited],owner:self)
        tracking = area; addTrackingArea(area); super.updateTrackingAreas()
    }
    override func mouseMoved(with event: NSEvent) { highlight(node(at: convert(event.locationInWindow,from:nil))?.id) }
    override func mouseExited(with event: NSEvent) { highlight(nil) }
    func highlight(_ id: String?) {
        let valid = geometry?.nodes.contains { $0.id == id } == true ? id : nil
        if hoveredID != valid { hoveredID = valid; needsDisplay = true }
    }
    func node(at point: CGPoint) -> FlowNodePlacement? {
        geometry?.nodes.first { $0.labelRect.contains(point) || $0.barRect.insetBy(dx:-5,dy:0).contains(point) }
    }
    override func mouseDown(with event: NSEvent) {
        guard interactive, !detached else { return }
        window?.makeFirstResponder(self)
        let node = node(at:convert(event.locationInWindow,from:nil))
        select(node?.id)
        if event.clickCount == 2, let path = node?.node.path, !path.isEmpty { open(path) }
    }
    func activate(_ action: SourceFlowNodeAction) {
        guard interactive, !detached, action.generation == generation, geometry?.nodes.contains(where: { $0.id == action.id }) == true else { return }
        select(action.id)
    }
    override func keyDown(with event: NSEvent) {
        guard interactive, !detached, let geometry else { return }
        let current = geometry.nodes.first { $0.id == selectedID } ?? geometry.nodes.first
        if event.keyCode == 53 { if selectedID != nil { select(nil); return }; super.keyDown(with:event); return }
        if event.keyCode == 36 || event.keyCode == 49 {
            if event.modifierFlags.contains(.command), let path = current?.node.path, !path.isEmpty { open(path) }
            else if let current { select(current.id) }
            return
        }
        guard let current, [123,124,125,126,115,119].contains(event.keyCode) else { super.keyDown(with:event); return }
        if selectedID == nil { select(current.id); scrollToVisible(current.labelRect); return }
        let column = geometry.nodes.filter { $0.node.column == current.node.column }
        if event.keyCode == 123 || event.keyCode == 124 {
            let target = current.node.column + (event.keyCode == 123 ? -1 : 1)
            if let next = geometry.nodes.filter({ $0.node.column == target }).min(by:{ abs($0.labelRect.midY-current.labelRect.midY) < abs($1.labelRect.midY-current.labelRect.midY) }) { select(next.id); scrollToVisible(next.labelRect) }
        } else if let index = column.firstIndex(where:{ $0.id == current.id }) {
            let next = event.keyCode == 115 ? 0 : event.keyCode == 119 ? column.count-1 : min(column.count-1,max(0,index+(event.keyCode == 125 ? 1 : -1)))
            select(column[next].id); scrollToVisible(column[next].labelRect)
        }
    }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return super.becomeFirstResponder() }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return super.resignFirstResponder() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); ribbonGradients.removeAll(); needsDisplay = true }
    func detach() {
        detached = true; generation = UUID(); select = { _ in }; open = { _ in }; graph = nil; geometry = nil
        hoveredID = nil; selectedID = nil; ribbonGradients.removeAll(); setAccessibilityChildren([]); removeAllToolTips()
        if let tracking { removeTrackingArea(tracking); self.tracking = nil }
    }
}
