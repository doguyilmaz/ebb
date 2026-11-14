import AppKit

@MainActor
final class SourceConnectionsCoordinator: NSObject, NSTableViewDelegate, NSTableViewDataSource {
    weak var table: NativeFileTableView?
    var open: (String) -> Void = { _ in }
    var copy: (String) -> Void = { NSPasteboard.general.clearContents(); NSPasteboard.general.setString($0,forType:.string) }
    private var rows: [SourceConnection] = []
    private var generation = UUID()
    private var detached = false
    private var interactive = true
    func setInteractive(_ value: Bool) { if !detached && interactive != value {interactive=value;generation=UUID();table?.isEnabled=value} }
    func update(_ rows: [SourceConnection]) { guard !detached, self.rows != rows else {return};self.rows = rows; generation = UUID();table?.reloadData();if !rows.isEmpty {table?.scrollRowToVisible(0)} }
    func numberOfRows(in tableView: NSTableView) -> Int {rows.count}
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {NativeFileRowView()}
    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        guard rows.indices.contains(row),let id=column?.identifier else{return nil}
        let cell=tableView.makeView(withIdentifier:id,owner:self) as? SourceConnectionCell ?? SourceConnectionCell();cell.identifier=id;cell.configure(rows[row]);return cell
    }
    func menu(row: Int) -> NSMenu? {
        guard !detached,interactive,rows.indices.contains(row) else{return nil}
        let record=rows[row], menu=NSMenu(), action=SourceConnectionAction(generation:generation,id:record.id)
        for (title,selector) in [("Copy connection",#selector(copyConnection(_:)))] {
            let item=NSMenuItem(title:title,action:selector,keyEquivalent:"");item.target=self;item.representedObject=action;menu.addItem(item)
        }
        if record.path != nil {let item=NSMenuItem(title:"Open folder in Explorer",action:#selector(openFolder(_:)),keyEquivalent:"");item.target=self;item.representedObject=action;menu.addItem(item)}
        return menu
    }
    @objc func openSelected() {
        guard !detached,interactive,let row=table?.selectedRow,rows.indices.contains(row),let path=rows[row].path else{return}
        open(path)
    }
    func handleKey(_ event:NSEvent) -> Bool {
        guard !detached,interactive,event.keyCode==36 else{return false}
        openSelected();return true
    }
    private func record(_ item: NSMenuItem) -> SourceConnection? {guard !detached,interactive,let action=item.representedObject as? SourceConnectionAction,action.generation==generation else{return nil};return rows.first{$0.id==action.id}}
    @objc private func copyConnection(_ item:NSMenuItem) {if let record=record(item){copy(record.label+" · "+DiskFormat.bytes(record.bytes))}}
    @objc private func openFolder(_ item:NSMenuItem) {if let path=record(item)?.path{open(path)}}
    func detach() {detached=true;generation=UUID();table?.delegate=nil;table?.dataSource=nil;table?.contextMenuProvider=nil;table?.keyHandler=nil;table?.target=nil;table?.doubleAction=nil;table?.reloadData();table=nil;rows=[];open={_ in};copy={_ in}}
}
