import SwiftUI

struct InsightsStatusBar: View {
    let phase: InsightsReadPhase
    let noun: String
    let retry: () -> Void
    @State private var details = false
    @StateObject private var loadingGate = DelayedLoadingGate()
    var body: some View {
        HStack(spacing: 8) {
            if phase.isLoading {
                if loadingGate.isVisible {
                    ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 16, height: 16)
                    Text("Reading \(noun)…")
                }
            }
            else if phase.error != nil {
                Image(systemName: "exclamationmark.circle").foregroundStyle(EbbTheme.warning)
                Text("Couldn’t read \(noun).")
                Button("Details…") { details = true }.popover(isPresented: $details) {
                    WorkspaceScrollView { Text(phase.error ?? "").font(.system(size: 14)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).padding(20) }.frame(width: 390, height: 220)
                }
                Button("Retry", action: retry)
            }
        }.font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).frame(height: 28).frame(maxWidth: .infinity, alignment: .trailing)
            .onAppear { loadingGate.update(loading: phase.isLoading) }
            .onChange(of: phase.isLoading) { loadingGate.update(loading: $0) }
    }
}
