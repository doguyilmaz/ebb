import EbbCore
import SwiftUI

struct OperationPlanRestoreView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var history: OperationHistoryState
    let owner: EbbClient
    let scope: OperationPlanRestore
    let close: () -> Void
    @State private var selected: Set<String>

    init(store: EbbStore, owner: EbbClient, scope: OperationPlanRestore, close: @escaping () -> Void) {
        self.store = store
        history = store.operationHistory
        self.owner = owner
        self.scope = scope
        _selected = State(initialValue: scope.initialSelection)
        self.close = close
    }

    private var connected: Bool { store.client === owner }
    private var current: Bool { connected && history.planRestore(for: scope.planID) == scope }
    private var run: OperationPlanRestoreRun? { history.planRestoreRun.flatMap { $0.planID == scope.planID ? $0 : nil } }
    private var running: Bool { run.map { !$0.finished } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Put back from this cleanup").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Text("Choose items from the cleanup record. ebb checks the Trash again before restoring each file and skips occupied locations.")
                    .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24).padding(.vertical, 18)
            WorkspaceDivider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            WorkspaceDivider()
            footer.padding(.horizontal, 24).frame(height: 58)
        }
        .frame(width: 680, height: 520).background(EbbTheme.paper)
        .foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle())
        .interactiveDismissDisabled(running)
        .onExitCommand { if !running { finish() } }
    }

    @ViewBuilder private var content: some View {
        if !connected {
            Text("The history connection changed. Reopen this record to review what can be put back.")
                .foregroundStyle(EbbTheme.secondary).padding(.horizontal, 24)
        } else if let run {
            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    section("Items", count: run.items.count) {
                        ForEach(run.items) { receipt in row(receipt, status: status(run.result(for: receipt), finished: run.finished)) }
                    }
                }.padding(.horizontal, 24).padding(.bottom, 14)
            }
        } else if current {
            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if scope.historyLimited {
                        Label("Only loaded history is included. Load older records to check for more items from this cleanup.", systemImage: "info.circle")
                            .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true).padding(.vertical, 12)
                    }
                    if scope.eligible.isEmpty {
                        Text("Nothing from this cleanup can be put back automatically.")
                            .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary).padding(.vertical, 14)
                    } else {
                        section("Recorded Trash moves", count: scope.eligible.count, detail: "Unchecked items won’t be restored.") {
                            ForEach(scope.eligible) { receipt in row(receipt, status: nil, selectable: true) }
                        }
                    }
                    ForEach(scope.exclusions) { group in
                        section("Not included · " + group.reason.title, count: group.receipts.count, detail: group.reason.detail) {
                            ForEach(group.receipts) { receipt in row(receipt, status: nil) }
                        }
                    }
                }.padding(.horizontal, 24).padding(.bottom, 14)
            }
        } else {
            Text("This cleanup changed. Close this window and review the latest records.").foregroundStyle(EbbTheme.secondary).padding(.horizontal, 24)
        }
    }

    @ViewBuilder private var footer: some View {
        HStack(spacing: 12) {
            if let run, connected {
                if run.finished {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(summary(run)).font(EbbTheme.body.weight(.medium))
                        if let reason = run.stopReason {
                            Text(reason).font(EbbTheme.caption).foregroundStyle(EbbTheme.orange).lineLimit(2).help(reason)
                        }
                    }
                } else {
                    ProgressView("Putting back \(min(run.attempted + 1, run.items.count).formatted()) of \(run.items.count.formatted())…")
                        .controlSize(.small)
                }
                Spacer(minLength: 8)
                if run.finished {
                    Button("Done", action: finish).keyboardShortcut(.defaultAction)
                } else {
                    Button(run.stopRequested ? "Stopping…" : "Stop after this item", action: history.requestPlanRestoreStop)
                        .disabled(run.stopRequested || run.attempted + 1 == run.items.count)
                }
            } else {
                if current, !scope.eligible.isEmpty {
                    Text(scopeSummary(scope)).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(2)
                }
                Spacer(minLength: 8)
                Button("Cancel", action: finish).keyboardShortcut(.cancelAction)
                if current, !scope.eligible.isEmpty {
                    let count = selected.count
                    Button(count == 1 ? "Put Back 1 Item" : "Put Back \(count.formatted()) Items") {
                        Task { [selected] in await store.restorePlanReceipts(scope, selecting: selected, from: owner) }
                    }
                    .buttonStyle(EbbButtonStyle(tone: .primary)).keyboardShortcut(.defaultAction)
                    .disabled(selected.isEmpty || store.working || !history.canRestorePlan(scope, client: owner))
                    .help(store.working ? "Wait while ebb finishes its current task." : "Put these items back from the Trash.")
                    .accessibilityIdentifier("history.plan-restore.confirm")
                }
            }
        }.font(EbbTheme.caption)
    }

    private func finish() {
        history.dismissPlanRestore()
        close()
    }

    private func scopeSummary(_ scope: OperationPlanRestore) -> String {
        let bytes = scope.eligible.reduce(UInt64.zero) { total, receipt in
            selected.contains(receipt.id) ? total.addingBytes(receipt.operation.bytes) : total
        }
        let left = scope.total - selected.count
        let size = DiskFormat.bytes(bytes)
        return left == 0 ? "\(size) recorded" : "\(size) recorded · \(left.formatted()) not included"
    }

    private func summary(_ run: OperationPlanRestoreRun) -> String {
        [(run.restoredCount, "put back"), (run.failedCount, "need checking"), (run.untriedCount, "not tried")]
            .filter { $0.0 > 0 }
            .map { "\($0.0.formatted()) \($0.1)" }
            .joined(separator: " · ")
    }

    private func status(_ result: OperationPlanRestoreRun.ItemResult, finished: Bool) -> (title: String, message: String?, warning: Bool) {
        switch result {
        case .pending: (finished ? "Not tried" : "Waiting", nil, false)
        case .restored: ("Put back", nil, false)
        case .restoredWithAttention(let message): ("Put back", message, true)
        case .failed(let message): ("Check in Finder", message, true)
        }
    }

    @ViewBuilder private func section<Rows: View>(_ title: String, count: Int, detail: String? = nil, @ViewBuilder rows: () -> Rows) -> some View {
        Section {
            rows()
        } header: {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(title) (\(count.formatted()))").font(EbbTheme.caption.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                if let detail {
                    Text(detail).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .background(EbbTheme.raised)
        }
    }

    private func row(_ receipt: OperationReceipt, status: (title: String, message: String?, warning: Bool)?, selectable: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if selectable {
                Toggle(isOn: Binding(get: { selected.contains(receipt.id) }, set: { checked in
                    if checked { selected.insert(receipt.id) } else { selected.remove(receipt.id) }
                })) {
                    Text("Put back \(receipt.name)")
                }
                .toggleStyle(.checkbox).labelsHidden()
                .accessibilityLabel("Put back \(receipt.operation.path)")
                .accessibilityIdentifier("history.restore.item." + receipt.id)
            } else {
                Image(systemName: receipt.symbol).foregroundStyle(EbbTheme.secondary).frame(width: 16).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(receipt.name).font(EbbTheme.body).lineLimit(1).truncationMode(.middle).help(receipt.name)
                Text(receipt.operation.path).font(EbbTheme.mono).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(receipt.operation.path)
                if selectable, receipt.operation.appContext?.serviceLabel != nil {
                    Label("Restoring the file won’t restart the helper.", systemImage: "gearshape")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.warning)
                }
                if let message = status?.message {
                    Text(message).font(EbbTheme.caption).foregroundStyle(EbbTheme.orange)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if let status {
                Text(status.title).font(EbbTheme.caption.weight(.medium))
                    .foregroundStyle(status.warning ? EbbTheme.orange : status.title == "Put back" ? EbbTheme.tide : EbbTheme.secondary)
            } else {
                Text(receipt.sizeLabel).font(EbbTheme.caption).monospacedDigit().foregroundStyle(EbbTheme.secondary)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .overlay(alignment: .bottom) { WorkspaceDivider() }
    }
}
