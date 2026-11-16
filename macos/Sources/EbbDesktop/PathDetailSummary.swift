import EbbCore
import SwiftUI

struct PathDetailSummary: View {
    let item: FileItem
    var stacked = false

    var body: some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 18) {
                    amount
                    if item.kind == "dir" { fileCount }
                    VStack(alignment: .leading, spacing: 18) { metadata }
                }
            } else {
                HStack(alignment: .center, spacing: 32) {
                    amount
                    Spacer(minLength: 16)
                    metadata
                    if item.kind == "dir" { fileCount }
                }
            }
        }.accessibilityElement(children: .contain)
    }

    private var amount: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(DiskFormat.bytes(item.alloc)).font(EbbTheme.number(32)).monospacedDigit()
            Text("on disk").font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
        }.fixedSize(horizontal: true, vertical: false)
    }

    private var fileCount: some View {
        Text("\(item.files.formatted()) \(item.files == 1 ? "file" : "files")").font(.system(size: 15)).monospacedDigit()
    }

    @ViewBuilder private var metadata: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Last modified").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
            Text(item.modified > 0 ? DiskFormat.fileDate(item.modified) : "Not available").font(.system(size: 14, weight: .medium))
        }
        if item.bytes != item.alloc {
            VStack(alignment: .leading, spacing: 5) {
                Text("Estimated reclaimable").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                Text(DiskFormat.bytes(item.bytes)).font(.system(size: 14, weight: .medium)).monospacedDigit()
            }.help("Shared or linked data can keep space in use. Cleanup reviews check what can be removed. Items in Trash keep using disk space until it is emptied.")
        }
    }
}
