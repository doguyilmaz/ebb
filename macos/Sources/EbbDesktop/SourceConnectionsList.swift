import AppKit
import SwiftUI

struct SourceConnectionsList: NSViewRepresentable {
    let rows: [SourceConnection]
    let open: (String) -> Void
    func makeCoordinator() -> SourceConnectionsCoordinator {SourceConnectionsCoordinator()}
    func makeNSView(context: Context) -> NativeFileScrollView {
        let scroll=NativeFileScrollView(),table=NativeFileTableView()
        table.headerView=nil;table.rowHeight=64;table.intercellSpacing = .zero;table.backgroundColor = .clear;table.focusRingType = .none
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        let column=NSTableColumn(identifier:.init("connection"));column.width=320;column.minWidth=220;column.resizingMask = .autoresizingMask;table.addTableColumn(column)
        table.delegate=context.coordinator;table.dataSource=context.coordinator;table.target=context.coordinator;table.doubleAction=#selector(SourceConnectionsCoordinator.openSelected);table.keyHandler={[weak coordinator=context.coordinator] in coordinator?.handleKey($0) ?? false};context.coordinator.table=table
        table.contextMenuProvider = {[weak coordinator=context.coordinator] in coordinator?.menu(row:$0)}
        table.setAccessibilityLabel("Storage flow connections")
        scroll.drawsBackground=false;scroll.borderType = .noBorder;scroll.automaticallyAdjustsContentInsets=false
        scroll.contentInsets=NSEdgeInsets(top:2,left:0,bottom:24,right:14);scroll.hasVerticalScroller=true;scroll.autohidesScrollers=true;scroll.scrollerStyle = .overlay;scroll.verticalScroller?.controlSize = .small;scroll.documentView=table
        ScrollBottomFadeView.install(in:scroll,color:EbbTheme.nativePanel)
        return scroll
    }
    func updateNSView(_ view:NativeFileScrollView,context:Context) {context.coordinator.open=open;context.coordinator.setInteractive(context.environment.isEnabled);context.coordinator.update(rows)}
    static func dismantleNSView(_ view:NativeFileScrollView,coordinator:SourceConnectionsCoordinator) {coordinator.detach()}
}
