import AppKit

final class AppListReloadRecorder: NSTableView {
    private(set) var reloads = 0
    private(set) var requestedRows: [Int] = []
    override func scrollRowToVisible(_ row: Int) {
        requestedRows.append(row)
        super.scrollRowToVisible(row)
    }
    override func reloadData() { reloads += 1; super.reloadData() }
}
