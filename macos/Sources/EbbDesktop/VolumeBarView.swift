import EbbCore
import SwiftUI

struct VolumeBarView: View {
    let disk: StorageBreakdown
    let apps: UInt64
    let cleanable: UInt64
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let segments = DiskComposition.segments(disk, apps: apps, cleanable: cleanable)
        let total = max(1, segments.reduce(Double(0)) { $0 + Double($1.bytes) })
        EbbCard {
            HStack {
                Text("Where the space is").font(EbbTheme.strong(15))
                Spacer()
                Text("Hover a part for details").font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
            }
            GeometryReader { geometry in
                HStack(spacing: 1) {
                    ForEach(segments) { segment in
                        let width = max(0, (geometry.size.width - CGFloat(max(0, segments.count - 1))) * Double(segment.bytes) / total)
                        VStack(alignment: .leading, spacing: 3) {
                            Spacer(minLength: 0)
                            if width > 90 {
                                Text(segment.title).font(EbbTheme.strong(12))
                                Text(DiskFormat.bytes(segment.bytes)).font(EbbTheme.body(11)).monospacedDigit()
                            }
                        }.padding(width > 90 ? 10 : 0).frame(width: width, height: 64, alignment: .bottomLeading)
                            .foregroundStyle(EbbChartInk.color(on: segment.color, scheme: scheme))
                            .background(segment.color)
                            .help("\(segment.title): \(DiskFormat.bytes(segment.bytes))")
                            .accessibilityLabel("\(segment.title), \(DiskFormat.bytes(segment.bytes))")
                    }
                }.clipShape(RoundedRectangle(cornerRadius: 9))
            }.frame(height: 64)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), alignment: .leading, spacing: 8) {
                ForEach(segments) { segment in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(segment.color).frame(width: 9, height: 9)
                        Text(segment.title).font(EbbTheme.body(11))
                        Text(DiskFormat.bytes(segment.bytes)).font(EbbTheme.body(10)).monospacedDigit().foregroundStyle(EbbTheme.muted)
                    }.lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
    }
}
