import EbbRuntime
import SwiftUI

struct MaintenanceTaskStatus: View {
    let phase: MaintenancePhase
    let kind: MaintenanceKind
    var preparing = false
    var failureTitle = "The request couldn’t be completed."
    let stop: () -> Void
    @State private var details = false

    private var failure: String? {
        if case .failed(let message) = phase { return message }
        return nil
    }
    private var message: String {
        if preparing { return "Reading folder details…" }
        if failure != nil { return failureTitle }
        if phase == .idle {
            return kind == .finderPreviews ? "Review the refresh before sending it to macOS." : "Choose a folder, then review its search refresh."
        }
        return phase.message(for: kind)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                Group {
                    if phase.isRunning || preparing { ProgressView().controlSize(.small) }
                    else if case .completed = phase { Image(systemName: "checkmark.circle").foregroundStyle(EbbTheme.tide) }
                    else if failure != nil { Image(systemName: "exclamationmark.circle").foregroundStyle(EbbTheme.orange) }
                    else { Image(systemName: "info.circle").foregroundStyle(EbbTheme.muted) }
                }.font(.system(size: 13)).frame(width: 16, height: 18).accessibilityHidden(true)
                Text(message).font(.system(size: 14))
                    .foregroundStyle(failure == nil ? EbbTheme.secondary : EbbTheme.orange)
                    .lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                if case .completed(let time) = phase {
                    Text(time.formatted(date: .abbreviated, time: .shortened))
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                }
                Spacer(minLength: 0)
                Group {
                    if phase.isRunning || preparing {
                        Button(preparing ? "Cancel" : "Stop", action: stop).disabled(phase == .stopping)
                    } else if failure != nil {
                        Button("Details…") { details = true }
                            .popover(isPresented: $details) { MaintenanceFailureDetails(message: failure ?? "") }
                    } else { Color.clear.accessibilityHidden(true) }
                }.frame(width: 82, height: 26)
            }
        }.frame(height: 84, alignment: .topLeading)
            .onChange(of: phase) { _ in if failure == nil { details = false } }
    }
}
