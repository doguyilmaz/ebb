import EbbCore
import SwiftUI

struct PathDetailSummary: View {
    let item: FileItem

    var body: some View {
        HStack(alignment: .center, spacing: 32) {
            amount
            Spacer(minLength: 16)
            metadata
            if item.kind == "dir", !item.onlineOnly { fileCount }
        }.accessibilityElement(children: .contain)
    }

    @ViewBuilder private var amount: some View {
        if item.onlineOnly {
            Text("Local size unavailable").font(EbbTheme.heading)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(DiskFormat.bytes(item.alloc)).font(EbbTheme.display).monospacedDigit()
                Text(item.recordedIssue == nil ? "on disk" : "at last scan").font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
            }.fixedSize(horizontal: true, vertical: false)
        }
    }

    private var fileCount: some View {
        Text("\(item.files.formatted()) \(item.files == 1 ? "file" : "files")").font(.system(size: 15)).monospacedDigit()
    }

    @ViewBuilder private var metadata: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Last modified").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
            Text(DiskFormat.hasFileDate(item.modified) ? DiskFormat.fileDate(item.modified) : "Not available").font(.system(size: 14, weight: .medium))
        }
        if !item.usesRecordedDetails, item.bytes != item.alloc {
            VStack(alignment: .leading, spacing: 5) {
                Text("Estimated reclaimable").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                Text(DiskFormat.bytes(item.bytes)).font(.system(size: 14, weight: .medium)).monospacedDigit()
            }.help("Shared or linked data can keep space in use. Cleanup reviews check what can be removed. Items in Trash keep using disk space until it is emptied.")
        }
    }
}
