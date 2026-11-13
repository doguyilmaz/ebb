import EbbCore
import SwiftUI

struct PlanReviewView: View {
    @ObservedObject var store: EbbStore
    let plan: Plan
    let approveOnly: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var confirmed = false
    @State private var running = false
    @State private var finished = false
    @State private var result: PlanResult?
    @State private var error: String?

    private var runnable: Int { plan.items.filter { $0.blocked == nil && $0.action.kind != "manual" }.count }
    private var appRemoval: Bool { plan.source == "native-apps" }
    private var appReset: Bool { plan.source == "native-app-reset" }
    private var appContext: Bool { appRemoval || appReset }
    private var uniformSafety: String? { Set(plan.items.map(\.safety)).count == 1 ? plan.items.first?.safety : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                EbbLabel(text: finished ? (appContext ? "Removal result" : "Cleanup result") : (appReset ? "Application data" : appRemoval ? "Application removal" : "Cleanup plan"))
                Spacer()
                Image(systemName: "checklist").foregroundStyle(EbbTheme.muted)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(finished ? (approveOnly ? "Plan approved." : (appContext ? "Removal finished" : "Cleanup finished")) : (appReset ? "Review the app reset" : appRemoval ? "Review the removal" : "Review the cleanup"))
                    .font(EbbTheme.strong(23)).tracking(-0.8)
                Spacer()
            }
            if let result {
                HStack(spacing: 25) {
                    EbbMetric(title: "Done", value: "\(result.done)", detail: "items processed")
                    EbbMetric(title: "Refused", value: "\(result.refused)", detail: "left untouched")
                    EbbMetric(title: "Failed", value: "\(result.failed)", detail: "check details below", accent: result.failed > 0)
                }
                WorkspaceScrollView {
                    VStack(alignment: .leading, spacing: 15) {
                        ForEach(result.ops) { operation in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(operation.path).font(EbbTheme.mono(10)).textSelection(.enabled)
                                Text(operation.result + (operation.error.map { ": " + $0 } ?? ""))
                                    .font(EbbTheme.body(12)).foregroundStyle(operation.result == "done" ? EbbTheme.green : EbbTheme.orange)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: min(260, max(80, CGFloat(result.ops.count) * 64)))
                Text("About \(DiskFormat.bytes(result.freed)) processed. Trashed items can be restored from Removed files. Their space is freed when Trash is emptied.")
                    .font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
            } else if finished {
                Text("Nothing has been touched. The client that made this plan can now execute it.").font(EbbTheme.body(13))
            } else {
                HStack {
                    Text("\(runnable.formatted()) \(runnable == 1 ? "item" : "items")\(appContext ? " · Move to Trash" : " to review")").font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
                    if let safety = uniformSafety { EbbBadge(text: safety) }
                    Spacer()
                    Text(DiskFormat.bytes(plan.bytes)).font(EbbTheme.number(28)).foregroundStyle(EbbTheme.ink)
                }
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(plan.items.enumerated()), id: \.offset) { index, item in
                            PlanReviewItemRow(item: item, index: index, appContext: appContext, showsSafety: uniformSafety == nil)
                        }
                    }
                }.frame(height: min(360, max(120, CGFloat(plan.items.count) * 100)))
                if plan.needsApproval {
                    HStack(spacing: 10) {
                        EbbCheckBox(title: "I reviewed the items and understand that some cannot be rebuilt", isOn: $confirmed)
                        Text("I understand what will be removed.").font(EbbTheme.strong(14))
                    }.padding(12).background(EbbTheme.paleOrange)
                }
                Text(appContext ? "These files move to Trash. Restore them from Removed files if needed." : "Trashed files can be restored. Permanent deletion and cleanup tool actions cannot be undone.")
                    .font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
            }
            if let error { Text(error).font(EbbTheme.body(12)).foregroundStyle(EbbTheme.orange).textSelection(.enabled) }
            HStack {
                if running { OperationProgressView(state: store.liveOperations, cleanup: true) }
                Spacer()
                Button(finished ? "Close" : "Go back") { dismiss() }.disabled(running).keyboardShortcut(.cancelAction)
                if !finished {
                    Button(approveOnly ? "Approve this plan" : (appContext ? "Move \(runnable) \(runnable == 1 ? "item" : "items") to Trash" : "Remove selected files")) { Task { await run() } }
                        .buttonStyle(EbbButtonStyle(tone: .primary)).keyboardShortcut(.defaultAction)
                        .disabled(running || runnable == 0 || (plan.needsApproval && !confirmed))
                }
            }
        }.padding(22).frame(width: 740).font(EbbTheme.body()).foregroundStyle(EbbTheme.ink)
            .background(EbbTheme.paper).buttonStyle(EbbButtonStyle())
            .interactiveDismissDisabled(running)
    }

    private func run() async {
        running = true
        error = nil
        do {
            result = try await store.execute(plan, approveOnly: approveOnly)
            finished = true
        } catch { self.error = error.localizedDescription }
        running = false
    }
}
