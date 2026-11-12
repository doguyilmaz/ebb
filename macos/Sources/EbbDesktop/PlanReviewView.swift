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

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                EbbLabel(text: finished ? (appRemoval ? "Removal result" : "Cleanup result") : (appRemoval ? "Application removal" : "Cleanup plan"))
                Spacer()
                Image(systemName: "checklist").foregroundStyle(EbbTheme.muted)
            }
            HStack(alignment: .firstTextBaseline) {
                Text(finished ? (approveOnly ? "Plan approved." : (appRemoval ? "Removal finished" : "Cleanup finished")) : (appRemoval ? "Review the removal" : "Review the cleanup"))
                    .font(EbbTheme.strong(23)).tracking(-0.8)
                Spacer()
            }
            if let result {
                HStack(spacing: 25) {
                    EbbMetric(title: "Done", value: "\(result.done)", detail: "items processed")
                    EbbMetric(title: "Refused", value: "\(result.refused)", detail: "left untouched")
                    EbbMetric(title: "Failed", value: "\(result.failed)", detail: "check details below", accent: result.failed > 0)
                }
                ScrollView {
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
                Text("About \(DiskFormat.bytes(result.freed)) processed. Items moved to Trash can be put back from Activity; their disk space is freed when Trash is emptied.")
                    .font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
            } else if finished {
                Text("Nothing has been touched. The client that made this plan can now execute it.").font(EbbTheme.body(13))
            } else {
                HStack {
                    EbbBadge(text: "\(runnable) \(runnable == 1 ? "item" : "items") to review")
                    Spacer()
                    Text(DiskFormat.bytes(plan.bytes)).font(EbbTheme.number(28)).foregroundStyle(EbbTheme.ink)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(plan.items.enumerated()), id: \.offset) { index, item in
                            HStack(alignment: .top, spacing: 16) {
                                Text(String(format: "%02d", index + 1)).font(EbbTheme.mono(10)).foregroundStyle(EbbTheme.muted).padding(.top, 5)
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(item.action.kind == "trash" ? "Move to Trash" : item.action.kind.capitalized).font(EbbTheme.strong(14))
                                        EbbBadge(text: item.safety, color: item.safety == "regenerable" ? EbbTheme.green : EbbTheme.orange)
                                        Spacer()
                                        Text(DiskFormat.bytes(item.bytes)).font(EbbTheme.mono(11))
                                    }
                                    Text(item.path).font(EbbTheme.mono(10)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                    if let blocked = item.blocked { Text(blocked).font(EbbTheme.body(11)).foregroundStyle(EbbTheme.orange) }
                                    ForEach(item.warnings, id: \.self) { Text($0).font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted) }
                                    if !item.command.isEmpty { Text(item.command.joined(separator: " ")).font(EbbTheme.mono(10)) }
                                    if let hint = item.action.hint { Text(hint).font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted) }
                                }
                            }.padding(.vertical, 16)
                                .overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 1) }
                        }
                    }
                }.frame(height: min(360, max(120, CGFloat(plan.items.count) * 100)))
                if plan.needsApproval {
                    HStack(spacing: 10) {
                        EbbCheckBox(title: "I reviewed the items and understand that some cannot be rebuilt", isOn: $confirmed)
                        Text("I reviewed these items. Some cannot be rebuilt by a tool.").font(EbbTheme.strong(12))
                    }.padding(12).background(EbbTheme.paleOrange)
                }
                Text("Moving to Trash can be undone. Deleting or running a tool cannot. Every item is checked again before it is touched.")
                    .font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
            }
            if let error { Text(error).font(EbbTheme.body(12)).foregroundStyle(EbbTheme.orange).textSelection(.enabled) }
            HStack {
                if running { OperationProgressView(state: store.liveOperations, cleanup: true) }
                Spacer()
                Button(finished ? "Close" : "Go back") { dismiss() }.disabled(running).keyboardShortcut(.cancelAction)
                if !finished {
                    Button(approveOnly ? "Approve this plan" : (appRemoval ? "Move \(runnable) \(runnable == 1 ? "item" : "items") to Trash" : "Clean \(DiskFormat.bytes(plan.bytes))")) { Task { await run() } }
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
