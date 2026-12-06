import AppKit

extension SourceFlowNSView {
    func rebuildAccessibility() {
        removeAllToolTips()
        let children = (geometry?.nodes ?? []).map { placement in
            let action = SourceFlowNodeAction(generation:generation,id:placement.id)
            let element = DiskMapAccessibilityElement { [weak self] in self?.activate(action) }
            element.setAccessibilityRole(.button); element.setAccessibilityParent(self)
            element.setAccessibilityLabel("\(placement.node.sourceRole): \(placement.node.sourceTitle), \(DiskFormat.bytes(placement.node.bytes)). Show direct connections.")
            element.setAccessibilityValue(selectedID == placement.id ? "Selected" : "")
            element.setAccessibilityEnabled(acceptsFirstResponder)
            element.setAccessibilityFrameInParentSpace(placement.labelRect.union(placement.barRect))
            addToolTip(placement.rect,owner:(placement.node.sourceTitle + " · " + DiskFormat.bytes(placement.node.bytes) + (placement.node.path.map { " · " + $0 } ?? "")) as NSString,userData:nil)
            return element
        }
        setAccessibilityRole(.group); setAccessibilityLabel("Storage flows: places, owners and file kinds")
        setAccessibilityChildren(children)
    }
}
