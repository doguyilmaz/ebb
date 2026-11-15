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
                else { Image(systemName: state.error == nil ? "shippingbox" : "exclamationmark.circle").foregroundStyle(tint) }
            }.frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(state.work?.title ?? (available ? state.notice : "Connect to manage Homebrew on this Mac"))
                    .font(.system(size: 14, weight: state.work == nil ? .regular : .semibold))
                    .lineLimit(1).truncationMode(.middle).help(state.work?.title ?? state.notice)
                Text(state.work?.detail ?? (state.error == nil ? "Review each change before it runs." : "Previous results are kept. Open details before retrying."))
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if state.error != nil {
                Button("Details") { showError = true }.popover(isPresented: $showError) { MaintenanceFailureDetails(message: state.error ?? "") }
            }
            if state.isRunning {
                Button { state.requestStop() } label: { Label(state.work == .stopping ? "Stopping…" : "Stop", systemImage: "stop.fill") }
                    .disabled(state.work == .stopping)
            }
        }.padding(.horizontal, 24).frame(height: 68)
            .background(tint.opacity(state.work == nil ? 0 : 0.035))
            .accessibilityElement(children: .contain)
    }
    private var tint: Color { state.error == nil ? EbbTheme.tide : EbbTheme.orange }
}
