import SwiftUI

struct BrewOperationStatus: View {
    @ObservedObject var state: BrewState
    let unavailable: String?
    let showPackage: (String) -> Void
    @State private var showError = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(tint.opacity(0.09))
                if state.work != nil { ProgressView().controlSize(.small) }
                else { Image(systemName: symbol).foregroundStyle(tint) }
            }.frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 4) {
                statusHeading
                Text(detail)
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1).help(state.statusDetail)
                    .accessibilityLabel(state.statusDetail)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if let package = state.operationPackage, state.selected?.id != package.id {
                Button("View package") { showPackage(package.id) }.buttonStyle(.borderless)
                    .foregroundStyle(EbbTheme.tide).help(package.name)
            }
            if state.phase != nil || state.workInstallation != nil {
                VStack(alignment: .trailing, spacing: 4) {
                    if let phase = state.phase {
                        BrewExecutionSteps(phase: phase, stopping: state.work == .stopping)
                    }
                    if let installation = state.workInstallation {
                        Label(installation.rawValue, systemImage: "externaldrive")
                            .font(EbbTheme.caption)
                            .foregroundStyle(EbbTheme.secondary)
                            .accessibilityLabel("Homebrew operation installation \(installation.rawValue)")
                    }
                }
                .fixedSize()
            }
            ZStack(alignment: .trailing) {
                if state.error != nil {
                    Button("Details") { showError = true }.popover(isPresented: $showError) { MaintenanceFailureDetails(message: state.error ?? "") }
                }
                if state.isRunning {
                    BrewStopButton(state: state)
                }
            }.frame(width: 104, height: 36)
        }.padding(.horizontal, 18).frame(height: 62)
            .background(tint.opacity(state.work == nil ? 0 : 0.035))
            .accessibilityElement(children: .contain)
    }

    private var statusHeading: some View {
        let title = state.work == nil ? unavailable ?? state.statusTitle : state.statusTitle
        return Group {
            if let action = packageHeading, let package = state.operationPackage?.name {
                HStack(spacing: 7) {
                    Text(action).fixedSize()
                    Text("·").foregroundStyle(EbbTheme.muted).accessibilityHidden(true)
                    Text(verbatim: package).lineLimit(1).truncationMode(.middle)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
            } else {
                Text(title).lineLimit(1).truncationMode(.middle)
            }
        }
        .font(EbbTheme.body.weight(packageHeading != nil || state.work != nil ? .semibold : .regular))
        .help(title)
    }

    private var packageHeading: String? {
        if state.work != nil { return state.packageStatusHeading }
        return unavailable == nil ? state.packageResultHeading : nil
    }

    private var detail: String {
        guard let phase = state.phase else { return state.statusDetail }
        if state.work == .stopping {
            if state.isReadingOperationResult { return state.statusDetail }
            return phase == .validating ? "Stopping before changes." : "Changes already made may remain."
        }
        switch phase {
        case .validating: return "Checking the package and setup."
        case .applying: return "Checking installed versions next."
        case .checkingInventory: return "Showing the previous inventory."
        }
    }
    private var symbol: String {
        if state.error != nil { return "exclamationmark.circle" }
        if state.needsResultVerification { return "exclamationmark.circle" }
        guard let confirmed = state.resultConfirmed else {
            return state.packageResultHeading == nil ? "shippingbox" : "checkmark.circle"
        }
        return confirmed ? "checkmark.circle" : "info.circle"
    }
    private var tint: Color {
        state.error != nil || state.needsResultVerification || state.resultConfirmed == false ? EbbTheme.orange : EbbTheme.tide
    }
}

struct BrewStopButton: View {
    @ObservedObject var state: BrewState

    var body: some View {
        Button { state.requestStop() } label: { Label(title, systemImage: "stop.fill") }
            .disabled(state.work == .stopping)
            .help(state.isReadingOperationResult ? "Stop checking the installed inventory." : "Stop the current Homebrew task.")
    }

    private var title: String {
        if state.work == .stopping { return "Stopping…" }
        return state.isReadingOperationResult ? "Stop check" : "Stop"
    }
}
