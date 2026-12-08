import EbbCore
import SwiftUI

struct AgeChartView: View {
    let buckets: [AgeBucket]
    var readPhase: OverviewReadPhase = .ready
    var expanded = false
    var expand: (() -> Void)? = nil
    var showRecentFiles: (() -> Void)? = nil
    var overviewHeight: CGFloat = 368
    var embedded = false
    private var total: UInt64 { buckets.reduce(0) { $0 + $1.bytes } }
    private var old: UInt64 { buckets.filter { $0.days == 0 || $0.days > 365 }.reduce(0) { $0 + $1.bytes } }

    var body: some View {
        Group {
            if embedded { content }
            else { EbbCard(minimumHeight: expanded ? nil : overviewHeight) { content } }
        }.frame(maxWidth: .infinity)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: embedded ? 12 : 16) {
            HStack {
                Text("How old the data is").font(EbbTheme.heading)
                    .help("Age reflects each file’s last recorded modification, not when you last opened it.")
                Spacer()
                if let showRecentFiles, readPhase == .ready, total > 0 {
                    Button("Newest large files", action: showRecentFiles)
                        .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).font(EbbTheme.caption).fixedSize()
                        .help("Open the largest files in Browse, most recently changed first.")
                }
                if let expand { ChartExpandButton(chart: .ages, expand: expand).disabled(readPhase != .ready) }
            }
            if readPhase == .pending {
                Text("Reading file ages…").foregroundStyle(EbbTheme.muted)
            } else if readPhase != .ready {
                Text("File ages unavailable.").foregroundStyle(EbbTheme.muted)
            } else if total > 0 {
                Text("\(Int(Double(old) / Double(total) * 100))% has not changed in over a year")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                AgeChartPlot(buckets: buckets, expanded: expanded, overviewHeight: overviewHeight - (embedded ? 58 : 104))
            } else {
                Text("No allocated file data to compare in this scan.").foregroundStyle(EbbTheme.muted).frame(height: 145)
            }
        }
    }
}
