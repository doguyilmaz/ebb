import EbbCore
import SwiftUI

struct VolumeBarView: View {
    let disk: StorageBreakdown
    let apps: UInt64
    let cleanable: UInt64
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let segments = DiskComposition.segments(disk, apps: apps, cleanable: cleanable)
        EbbCard {
            HStack {
                Text("Disk capacity").font(.headline)
                Spacer()
                Text("\(DiskFormat.bytes(disk.used)) used of \(DiskFormat.bytes(disk.capacity))").font(.callout).foregroundStyle(.secondary).monospacedDigit()
            }
            ProgressView(value: Double(disk.used), total: Double(max(1, disk.capacity)))
                .progressViewStyle(.linear).tint(EbbTheme.tide).controlSize(.regular)
                .accessibilityLabel("Used disk space")
                .animation(EbbMotion.morph(reduceMotion: reduceMotion), value: disk.used)
            HStack(spacing: 22) {
                ForEach(segments) { segment in
                    HStack(spacing: 6) {
                        Circle().fill(segment.color).frame(width: 6, height: 6)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(segment.title).font(.system(size: 13)).foregroundStyle(.secondary)
                            Text(DiskFormat.bytes(segment.bytes)).font(.system(size: 13, weight: .medium)).monospacedDigit()
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}
