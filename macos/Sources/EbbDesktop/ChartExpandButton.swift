import SwiftUI

struct ChartExpandButton: View {
    let chart: WorkspaceChart
    let expand: () -> Void

    var body: some View {
        Button(action: expand) { Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 13, weight: .medium)).frame(width: 22, height: 22) }
            .buttonStyle(.borderless).foregroundStyle(EbbTheme.muted)
            .accessibilityLabel("Expand \(chart.title.lowercased())")
            .help("Expand in workspace")
    }
}
