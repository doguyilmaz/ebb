import EbbCore
import SwiftUI

struct PathDetailSummary: View {
    let item: FileItem
    var stacked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(DiskFormat.bytes(item.alloc)).font(EbbTheme.number(32)).monospacedDigit()
                Text("on disk").font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
                Spacer(minLength: 16)
                if item.kind == "dir", !stacked { fileCount }
            }
            if stacked {
                if item.kind == "dir" { fileCount }
                VStack(alignment: .leading, spacing: 18) { metadata }
            } else {
                HStack(alignment: .top, spacing: 32) { metadata; Spacer(minLength: 0) }
            }
        }.accessibilityElement(children: .contain)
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
