import EbbCore
import SwiftUI

struct PlanReviewView: View {
    @ObservedObject var store: EbbStore
    let plan: Plan
    let approveOnly: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var confirmed = false
    @State private var running = false
    @State private var discarding = false
    @State private var finished = false
    @State private var invalidReview = false
    @State private var execution: PlanExecutionOutcome?
    @State private var error: String?
    @State private var detailedPath: String?
    @State private var showingExecutionIssue = false

    private var result: PlanResult? { execution?.result }

    private var appRemoval: Bool { plan.source == "native-apps" }
    private var appReset: Bool { plan.source == "native-app-reset" }
    private var uniformSafety: String? { Set(plan.items.map(\.safety)).count == 1 ? plan.items.first?.safety : nil }
    private var approvedElsewhere: Bool { approveOnly && plan.approved }
    private var busy: Bool { running || discarding }
    private var reviewHeight: CGFloat { min(640, 340 + CGFloat(max(1, plan.items.count)) * 110) }
    private var title: String {
        if finished { return approveOnly ? "Review approved" : execution?.requiresAttention == true ? "Cleanup needs attention" : "Cleanup result" }
        if approvedElsewhere { return "Waiting for the client" }
        return appReset ? "Review app data" : appRemoval ? "Review the removal" : "Review the cleanup"
    }
    private var subtitle: String {
        if finished {
            if approveOnly { return "The requesting client can now run this approved review." }
            if (result?.unprocessed ?? 0) > 0 { return "Cleanup stopped. Completed actions and files left unprocessed are shown below." }
            return "The result for each selected item is shown below."
        }
        if approvedElsewhere { return "This review is approved. The requesting client can run it until it expires." }
        if !approveOnly, let name = plan.retainedApplicationName {
            return "\(name) stays installed. Review only the selected data below."
        }
        return approveOnly ? "Approval lets the requesting client run these actions. Every item is checked again first." : "Check the files and locations before anything changes."
    }

    var body: some View {
        let actions = PlanActionSummary(plan: plan)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(EbbTheme.title).tracking(-0.4).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Image(systemName: execution?.requiresAttention == true ? "exclamationmark.circle" : finished ? "checkmark.circle" : "checklist")
                        .font(.system(size: 23)).foregroundStyle(execution?.requiresAttention == true ? EbbTheme.orange : EbbTheme.tide).accessibilityHidden(true)
                }
                Text(subtitle)
                    .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).lineLimit(2)
            }.padding(24)

            HStack(spacing: 12) {
                if let result {
                    Text("\(result.done) done · \(result.refused + result.manual) kept · \(result.failed) failed").font(.system(size: 14, weight: .medium))
                    if result.unprocessed > 0 { Text("\(result.unprocessed) not processed").font(.system(size: 14)).foregroundStyle(EbbTheme.orange) }
                } else {
                    Text("\(actions.runnableCount.formatted()) \(actions.runnableCount == 1 ? "item" : "items")\(actions.movesToTrash ? " · Move to Trash" : " to review")").font(.system(size: 14))
                    if let safety = uniformSafety { EbbBadge(text: safety) }
                }
                Spacer()
                Text(DiskFormat.bytes(result?.freed ?? plan.bytes)).font(EbbTheme.number)
            }.padding(.horizontal, 24).padding(.vertical, 16).background(EbbTheme.panel)

            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if let result {
                        ForEach(result.ops) { operation in PlanResultRow(operation: operation, reveal: store.reveal) }
                        ForEach(plan.items.prefix(max(0, plan.items.count - result.unprocessed)).filter { $0.action.kind == "manual" }, id: \.path) { item in
                            PlanReviewItemRow(item: item, showsSafety: true, detailedPath: $detailedPath)
                        }
                        ForEach(plan.items.suffix(max(0, result.unprocessed)), id: \.path) { item in
                            PlanReviewItemRow(item: item, showsSafety: false, unprocessed: true, detailedPath: $detailedPath)
                        }
                    } else {
                        ForEach(Array(plan.items.enumerated()), id: \.offset) { _, item in
                            PlanReviewItemRow(item: item, showsSafety: uniformSafety == nil, detailedPath: $detailedPath)
                        }
                    }
                }.padding(.horizontal, 24)
            }.frame(maxHeight: .infinity)

            VStack(alignment: .leading, spacing: 12) {
                Group {
                    if running {
                        OperationProgressView(state: store.liveOperations, cleanup: true)
                    } else if discarding {
                        Text("Discarding review…")
                    } else if let error {
                        Text(error).foregroundStyle(EbbTheme.orange).textSelection(.enabled).help(error)
                    } else if let message = execution?.attentionMessage {
                        HStack(spacing: 12) {
                            Text("Cleanup needs attention. Completed actions stay completed.")
                            Button("Details") { showingExecutionIssue = true }
                                .popover(isPresented: $showingExecutionIssue) {
                                    CleanupIssueDetails(message: message).onExitCommand { showingExecutionIssue = false }
                                }
                        }.foregroundStyle(EbbTheme.orange)
                    } else if approvedElsewhere || (finished && approveOnly) {
                        Text("No files changed here. The requesting client can run the approved review.")
                    } else if finished {
                        Text(actions.movesToTrash ? "Items in Trash can be restored from Removed files. Space is freed when Trash is emptied." : actions.recoveryNote)
                    } else {
                        Text(actions.recoveryNote).foregroundStyle(actions.needsCaution ? EbbTheme.warning : EbbTheme.secondary)
                    }
                }.font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(2).frame(height: 36, alignment: .leading)

                HStack(spacing: 10) {
                    if !finished && !approvedElsewhere && plan.needsApproval {
                        EbbCheckBox(title: "I reviewed these items and understand what will be removed", isOn: $confirmed).disabled(busy)
                        Text("I reviewed these items and understand what will be removed.").font(.system(size: 14)).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }.frame(height: 36)

                HStack(spacing: 10) {
                    if !finished {
                        Button("Discard review") { Task { await discard() } }
                            .disabled(busy || invalidReview || !store.supportsReviewLifecycle)
                            .help("Forget this review. Files and your selections stay unchanged.")
                    }
                    Spacer()
                    Button(finished ? "Close" : "Review later") { dismiss() }.disabled(busy)
                    if !finished && !approvedElsewhere {
                        if actions.movesToTrash && !approveOnly {
                            confirmButton(actions).keyboardShortcut(.defaultAction)
                        } else {
                            confirmButton(actions)
                        }
                    }
                }
            }.padding(20).background(EbbTheme.panel)
        }.frame(width: 820, height: reviewHeight).font(.system(size: 14)).foregroundStyle(EbbTheme.ink)
            .background(EbbTheme.paper).buttonStyle(EbbButtonStyle()).interactiveDismissDisabled(busy || detailedPath != nil || showingExecutionIssue)
            .onExitCommand {
                if showingExecutionIssue { showingExecutionIssue = false }
                else if detailedPath != nil { detailedPath = nil }
                else if !busy { dismiss() }
            }
    }

    private func confirmButton(_ actions: PlanActionSummary) -> some View {
        Button(approveOnly ? "Approve for client" : actions.actionTitle,
               role: actions.needsCaution ? .destructive : nil) { Task { await run() } }
            .buttonStyle(EbbButtonStyle(tone: .primary))
            .disabled(busy || store.cleaning || invalidReview || !plan.isUnexpired || actions.runnableCount == 0 || (plan.needsApproval && !confirmed))
    }

    private func run() async {
        guard !busy, !finished else { return }
        running = true
        error = nil
        defer { running = false }
        do {
            execution = try await store.execute(plan, approveOnly: approveOnly)
            finished = true
        } catch EbbClientError.http(_, let message, let code) {
            error = message
            invalidReview = ["no-plan", "plan-expired", "plan-finished", "plan-running"].contains(code ?? "")
            await store.refreshReviews()
        } catch { self.error = error.localizedDescription }
    }

    private func discard() async {
        guard !busy, !finished else { return }
        discarding = true
        error = nil
        defer { discarding = false }
        do { try await store.discardReview(plan) }
        catch { self.error = error.localizedDescription; await store.refreshReviews() }
    }
}
