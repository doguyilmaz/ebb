import SwiftUI

struct BrewOperationStatus: View {
    @ObservedObject var state: BrewState
    let available: Bool
    @State private var showError = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(tint.opacity(0.09))
                if state.work != nil { ProgressView().controlSize(.small) }
                else { Image(systemName: symbol).foregroundStyle(tint) }
            }.frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(available || state.work != nil ? state.statusTitle : "Connect to manage Homebrew on this Mac")
                    .font(.system(size: 14, weight: state.work == nil ? .regular : .semibold))
                    .lineLimit(1).truncationMode(.middle).help(state.statusTitle)
                Text(state.statusDetail)
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1).help(state.statusDetail)
            }.frame(maxWidth: .infinity, alignment: .leading)
            ZStack(alignment: .trailing) {
                if state.error != nil {
                    Button("Details") { showError = true }.popover(isPresented: $showError) { MaintenanceFailureDetails(message: state.error ?? "") }
                }
                if state.isRunning {
                    Button { state.requestStop() } label: { Label(state.work == .stopping ? "Stopping…" : "Stop", systemImage: "stop.fill") }
                        .disabled(state.work == .stopping)
                }
            }.frame(width: 104, height: 36)
        }.padding(.horizontal, 24).frame(height: 68)
            .background(tint.opacity(state.work == nil ? 0 : 0.035))
            .accessibilityElement(children: .contain)
    }
    private var symbol: String {
        if state.error != nil { return "exclamationmark.circle" }
        guard let result = state.upgradeResult else { return "shippingbox" }
        return result.confirmed ? "checkmark.circle" : "info.circle"
    }
    private var tint: Color { state.error != nil || state.upgradeResult?.confirmed == false ? EbbTheme.orange : EbbTheme.tide }
}
