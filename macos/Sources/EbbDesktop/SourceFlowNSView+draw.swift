import AppKit

extension SourceFlowNSView {
    override func draw(_ dirtyRect: NSRect) {
        guard let geometry, let context = NSGraphicsContext.current?.cgContext else { return }
        let active = hoveredID ?? selectedID
        for ribbon in geometry.ribbons {
            let emphasized = active == nil || ribbon.from == active || ribbon.to == active
            let color = EbbTheme.nativePalette[ribbon.colorIndex]
            let alpha: CGFloat = !emphasized ? 0.055 : active == nil ? 0.25 : 0.46
            context.saveGState(); context.addPath(ribbon.path.cgPath); context.clip()
            let key=ribbon.colorIndex*3 + (!emphasized ? 0 : active == nil ? 1 : 2)
            if ribbonGradients[key] == nil {
                ribbonGradients[key]=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[color.withAlphaComponent(alpha).cgColor,color.withAlphaComponent(alpha*0.68).cgColor] as CFArray,locations:[0,1])
            }
            if let gradient=ribbonGradients[key] {context.drawLinearGradient(gradient,start:ribbon.start,end:ribbon.end,options:[])}
            context.restoreGState()
        }
        for column in 0..<3 {
            if let placement = geometry.nodes.first(where:{ $0.node.column == column }) {
                text(["Places","Owners","Kinds"][column],rect:CGRect(x:placement.rect.minX,y:7,width:placement.rect.width,height:20),font:.systemFont(ofSize:13,weight:.medium),color:.secondaryLabelColor)
            }
        }
        for placement in geometry.nodes {
            let selected = selectedID == placement.id, hovered = hoveredID == placement.id
            let color = EbbTheme.nativePalette[placement.colorIndex]
            color.setFill(); NSBezierPath(roundedRect:placement.barRect,xRadius:3,yRadius:3).fill()
            let plate = placement.labelRect.insetBy(dx:0,dy:0)
            EbbTheme.nativePanel.setFill(); NSBezierPath(roundedRect:plate,xRadius:7,yRadius:7).fill()
            if selected || hovered {
                color.withAlphaComponent(selected ? 0.13 : 0.065).setFill(); NSBezierPath(roundedRect:plate,xRadius:7,yRadius:7).fill()
            }
            if selected {
                color.withAlphaComponent(0.8).setStroke(); let outline = NSBezierPath(roundedRect:plate.insetBy(dx:0.75,dy:0.75),xRadius:6,yRadius:6); outline.lineWidth = 1.5; outline.stroke()
            }
            let label = CGRect(x:plate.minX+10,y:plate.minY+3,width:max(0,plate.width-20),height:19)
            text(placement.node.sourceTitle,rect:label,font:.systemFont(ofSize:14,weight:.medium),color:.labelColor)
            text(DiskFormat.bytes(placement.node.bytes),rect:label.offsetBy(dx:0,dy:18),font:.monospacedDigitSystemFont(ofSize:13,weight:.regular),color:.secondaryLabelColor)
        }
    }
    private func text(_ value: String, rect: CGRect, font: NSFont, color: NSColor) {
        let paragraph = NSMutableParagraphStyle(); paragraph.lineBreakMode = .byTruncatingMiddle
        (value as NSString).draw(in:rect,withAttributes:[.font:font,.foregroundColor:color,.paragraphStyle:paragraph])
    }
}
