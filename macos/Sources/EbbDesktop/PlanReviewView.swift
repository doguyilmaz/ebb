import EbbCore
import SwiftUI

struct PlanReviewView: View {
    @ObservedObject var store: EbbStore
    let plan: Plan
    let approveOnly: Bool
    private let actions: PlanActionSummary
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

    init(store: EbbStore, plan: Plan, approveOnly: Bool) {
        self.store = store
        self.plan = plan
        self.approveOnly = approveOnly
        actions = PlanActionSummary(plan: plan)
    }

    private var result: PlanResult? { execution?.result }

    private var appRemoval: Bool { plan.source == "native-apps" }
    private var appReset: Bool { plan.source == "native-app-reset" }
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

            summary(result.map(PlanReviewTally.completed) ?? actions.tallies, result: result)
            columnHeadings(showingResult: result != nil)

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
                    } else if plan.items.isEmpty {
                        Text("No files in this review").foregroundStyle(EbbTheme.secondary).padding(.vertical, 16)
                    } else {
                        ForEach(plan.items.indices, id: \.self) { index in
                            PlanReviewItemRow(item: plan.items[index], showsSafety: actions.uniformSafety == nil, detailedPath: $detailedPath)
                        }
                    }
                }.padding(.horizontal, 24)
            }.frame(maxHeight: .infinity)

            WorkspaceDivider()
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
                    } else if let result {
                        Text(PlanActionSummary.completionNote(for: result))
                    } else {
                        Text(actions.recoveryNote).foregroundStyle(actions.needsCaution ? EbbTheme.warning : EbbTheme.secondary)
                    }
                }.font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(2).frame(height: 36, alignment: .leading)

                if plan.needsApproval {
                    HStack(spacing: 10) {
                        if !finished && !approvedElsewhere {
                            EbbCheckBox(title: "I reviewed these items and understand what will be removed", isOn: $confirmed).disabled(busy)
                            Text("I reviewed these items and understand what will be removed.").font(.system(size: 14)).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }.frame(height: 36)
                }

                HStack(spacing: 10) {
                    if !finished {
                        Button("Discard review") { Task { await discard() } }
                            .disabled(busy || invalidReview || !store.supportsReviewLifecycle)
                            .help("Forget this review. Files and your selections stay unchanged.")
                    }
                    Spacer()
                    Button(finished ? "Close" : "Review later") { dismiss() }.disabled(busy)
                    if let result, PlanActionSummary.hasRestorableItems(in: result) {
                        Button("Open Removed files") {
                            dismiss()
                            store.section = .activity
                        }.buttonStyle(EbbButtonStyle(tone: .primary))
                            .disabled(store.client == nil)
                    }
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

    private func summary(_ tallies: [PlanReviewTally], result: PlanResult?) -> some View {
        HStack(spacing: 18) {
            if tallies.isEmpty {
                Text(result == nil ? "No planned actions" : "No completed actions").foregroundStyle(EbbTheme.secondary)
            }
            ForEach(tallies, id: \.title) { tally in
                VStack(alignment: .leading, spacing: 4) {
                    Text(tally.count.formatted()).font(EbbTheme.heading).monospacedDigit()
                    Text(tally.title).font(EbbTheme.caption)
                        .foregroundStyle(tally.drawsAttention ? EbbTheme.orange : EbbTheme.secondary)
                }.accessibilityElement(children: .ignore).accessibilityLabel("\(tally.count.formatted()) \(tally.title)")
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 4) {
                Text(DiskFormat.bytes(result?.freed ?? plan.bytes)).font(EbbTheme.number).monospacedDigit()
                Text(result == nil ? "Planned item size" : "Completed item size").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }.fixedSize().accessibilityElement(children: .combine)
                .help(result == nil ? "Estimated size of the files in planned actions."
                    : "Reported sizes for completed actions, including files moved to Trash.")
        }.padding(.horizontal, 24).frame(height: 66)
            .background(EbbTheme.panel)
            .overlay(alignment: .bottom) { WorkspaceDivider() }
    }

    private func columnHeadings(showingResult: Bool) -> some View {
        HStack(spacing: PlanReviewColumns.gap) {
            HStack(spacing: 10) {
                Text("File and location").accessibilityAddTraits(.isHeader)
                if !showingResult, let safety = actions.uniformSafety { EbbBadge(text: safety) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(showingResult ? "Outcome" : "Action").frame(width: PlanReviewColumns.actionWidth, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Text("Size").frame(width: PlanReviewColumns.sizeWidth, alignment: .trailing).accessibilityAddTraits(.isHeader)
        }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 24)
            .frame(height: 32)
            .overlay(alignment: .bottom) { WorkspaceDivider() }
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
