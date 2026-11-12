import SwiftUI

struct ScanIndicator: View {
    @ObservedObject var state: LiveScanState

    var body: some View {
        HStack(spacing: 7) {
            ProgressView().controlSize(.small)
            Text("Scanning · \((state.progress?.files ?? 0).formatted()) files")
                .font(EbbTheme.body(11)).monospacedDigit()
        }
        .help(state.progress?.path ?? "Reading your disk")
    }
}
