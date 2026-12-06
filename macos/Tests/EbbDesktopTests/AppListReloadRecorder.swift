import AppKit

final class AppListReloadRecorder: NSTableView {
    private(set) var reloads = 0
    override func reloadData() { reloads += 1; super.reloadData() }
}
