import AppKit
import EbbCore
import SwiftUI

struct OperationReceiptInspector: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var history: OperationHistoryState
    let receipt: OperationReceipt?
    @State private var showDetails = false
    @State private var trashResult: EbbCore.Operation?
    @State private var duplicateReview: DuplicateReviewRequest?
    @State private var configurationCheck: ConfigurationCheckRequest?
    @State private var planRestore: PlanRestoreRequest?

    private struct PlanRestoreRequest: Identifiable {
        let scope: OperationPlanRestore
        let owner: EbbClient
        var id: String { scope.planID }
    }

    private struct ConfigurationCheckRequest: Identifiable {
        let operation: EbbCore.Operation
        let owner: EbbClient
        var id: String { operation.id }
    }

    private struct DuplicateReviewRequest: Identifiable {
        let operation: EbbCore.Operation
        let owner: EbbClient
        let count: Int
        var id: String { operation.id }
    }

    init(store: EbbStore, receipt: OperationReceipt?) {
        self.store = store
        history = store.operationHistory
        self.receipt = receipt
    }

    var body: some View {
        VStack(spacing: 0) {
            if let receipt {
                WorkspaceScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(receipt.statusTitle, systemImage: receipt.symbol)
                                .font(EbbTheme.caption.weight(.semibold))
                                .foregroundStyle(receipt.needsAttention ? EbbTheme.orange : receipt.restored ? EbbTheme.tide : EbbTheme.muted)
                            Text(receipt.name).font(EbbTheme.title).lineLimit(2).truncationMode(.middle)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled).accessibilityAddTraits(.isHeader).help(receipt.name)
                            if let summary = receipt.appSummary {
                                Text(summary).font(EbbTheme.body).foregroundStyle(EbbTheme.secondary).lineLimit(2).help(summary)
                            }
                        }
                        HStack(alignment: .top, spacing: 16) {
                            VStack(alignment: .leading, spacing: 10) {
                                if history.resultPlanID != nil, let restoredAt = receipt.restoredAt {
                                    recordedTime("Moved to Trash", time: receipt.operation.time)
                                    recordedTime("Put back", time: restoredAt)
                                } else {
                                    recordedTime("Recorded", time: receipt.operation.time)
                                }
                            }
                            Spacer(minLength: 4)
                            VStack(alignment: .trailing, spacing: 6) {
                                Text(receipt.showsReviewedSize ? "Reviewed size" : "Size").foregroundStyle(EbbTheme.muted)
                                Text(receipt.sizeLabel).monospacedDigit()
                            }
                        }.font(EbbTheme.caption)
                        WorkspaceDivider()
                        location(receipt)
                        outcome(receipt)
                        planRestoreEntry(receipt)
                        duplicateLocations(receipt)
                        configurationReferences(receipt)
                        details(receipt)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(22)
                }.id(receipt.id)
            } else if let target = history.pendingResultOperation {
                EmptyState(title: "Find this cleanup record", message: pendingRecordMessage,
                           symbol: "doc.text.magnifyingglass", background: .clear) {
                    VStack(spacing: 6) {
                        Text(OperationReceipt(operation: target, restored: false).name)
                            .font(EbbTheme.body.weight(.semibold)).lineLimit(2).truncationMode(.middle)
                        Text(target.path).font(EbbTheme.mono).foregroundStyle(EbbTheme.secondary)
                            .lineLimit(3).truncationMode(.middle).textSelection(.enabled).help(target.path)
                    }
                }
            } else {
                EmptyState(title: "Select an item", message: "Its original location and recovery options will appear here.", symbol: "doc.text.magnifyingglass", background: .clear) { EmptyView() }
            }
            WorkspaceDivider().opacity(receipt == nil ? 0 : 1)
            actions.frame(height: 56)
        }.frame(maxHeight: .infinity)
            .onChange(of: receipt?.id) { _ in showDetails = false }
            .sheet(item: $trashResult) { operation in
                if let outcome = operation.trashOutcome {
                    TrashResultDetails(operation: operation, outcome: outcome, closeTitle: "Done") { trashResult = nil }
                        .frame(width: 620, height: 460)
                }
            }
            .sheet(item: $duplicateReview) { request in
                DuplicateHistoryLocationsView(store: store, owner: request.owner, operation: request.operation, count: request.count) {
                    duplicateReview = nil
                }
            }
            .sheet(item: $configurationCheck) { request in
                AppConfigurationReferencesView(store: store, owner: request.owner, operation: request.operation) {
                    configurationCheck = nil
                }
            }
            .sheet(item: $planRestore) { request in
                OperationPlanRestoreView(store: store, owner: request.owner, scope: request.scope) {
                    planRestore = nil
                }
            }
    }

    private func recordedTime(_ title: String, time: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).foregroundStyle(EbbTheme.muted)
            Text(DiskFormat.date(time)).lineLimit(1).help(time)
        }
    }

    @ViewBuilder private func configurationReferences(_ receipt: OperationReceipt) -> some View {
        if receipt.canCheckConfiguration, store.engineCapabilities.contains("app-configuration-references-v1") {
            Button {
                guard let owner = store.client else { return }
                configurationCheck = ConfigurationCheckRequest(operation: receipt.operation, owner: owner)
            } label: {
                Label("Check configuration references…", systemImage: "doc.text.magnifyingglass")
            }
            .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
            .disabled(store.client == nil)
            .help("Find settings files that mention this app’s earlier location")
            .accessibilityIdentifier("history.app.configuration-references")
        }
    }

    @ViewBuilder private func planRestoreEntry(_ receipt: OperationReceipt) -> some View {
        if store.engineCapabilities.contains("reviewed-restore-v1"), let client = store.client, let scope = history.planRestore(for: receipt.operation.planId) {
            let run = history.planRestoreRun.flatMap { $0.planID == scope.planID ? $0 : nil }
            let others = scope.eligible.count - (scope.includes(receipt) ? 1 : 0)
            if run != nil || others > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    Text(run.map { $0.finished ? "Restore from this cleanup finished" : "Putting back items from this cleanup…" }
                         ?? "From this cleanup · \(scope.eligible.count.formatted()) of \(scope.total.formatted()) eligible")
                        .font(EbbTheme.caption.weight(.semibold))
                    Button(run == nil ? "Review items to put back…" : "View restore results…") {
                        if history.planRestoreRun?.planID != scope.planID { history.dismissPlanRestore() }
                        planRestore = PlanRestoreRequest(scope: scope, owner: client)
                    }
                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                    .help("Review every item from this cleanup before anything is put back")
                    .accessibilityIdentifier("history.plan-restore")
                }
            }
        }
    }

    private var pendingRecordMessage: String {
        if history.phase.loading { return "Reading cleanup history…" }
        if history.phase.isFailure { return "Use the history controls to try again." }
        if history.nextCursor != nil { return "Load older records to find this item." }
        return "This record hasn’t appeared in the available history."
    }

    @ViewBuilder private func duplicateLocations(_ receipt: OperationReceipt) -> some View {
        if let record = receipt.operation.duplicateReview, record.keptCount > 0 {
            let count = record.keptCount
            VStack(alignment: .leading, spacing: 6) {
                Text("\(count.formatted()) \(count == 1 ? "copy" : "copies") left out of cleanup")
                    .font(EbbTheme.caption.weight(.semibold))
                if record.locationsSaved {
                    Button("View recorded locations…") {
                        guard let owner = store.client else { return }
                        duplicateReview = DuplicateReviewRequest(operation: receipt.operation, owner: owner, count: count)
                    }
                        .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                        .disabled(store.client == nil)
                        .accessibilityIdentifier("history.duplicates.locations")
                } else {
                    Text("The locations could not be saved with this history record.")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
            }
        }
    }

    @ViewBuilder private func location(_ receipt: OperationReceipt) -> some View {
        if !receipt.operation.path.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Original location").font(EbbTheme.caption.weight(.semibold)).foregroundStyle(EbbTheme.secondary)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(receipt.operation.path, forType: .string)
                    } label: { Image(systemName: "doc.on.doc") }
                        .buttonStyle(.borderless).help("Copy original location").accessibilityLabel("Copy original location")
                }
                Text(receipt.operation.path).font(EbbTheme.mono).lineLimit(3).truncationMode(.middle)
                    .textSelection(.enabled).help(receipt.operation.path)
            }
        }
    }

    private func outcome(_ receipt: OperationReceipt) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(explanation(receipt)).font(EbbTheme.body).fixedSize(horizontal: false, vertical: true)
            if let outcome = receipt.operation.trashOutcome {
                Text(TrashResultDetails.summary(outcome)).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                Button("View Trash results…") { trashResult = receipt.operation }
                    .foregroundStyle(EbbTheme.tide)
            }
            if let failure = history.restoreFailure, failure.operation == receipt.operation {
                Label("Couldn’t put back", systemImage: "exclamationmark.circle").font(EbbTheme.body.weight(.semibold))
                    .foregroundStyle(EbbTheme.orange)
                Text(failure.message).font(EbbTheme.body).foregroundStyle(EbbTheme.orange)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            if let error = receipt.operation.error, !error.isEmpty {
                Text(error).font(EbbTheme.body).foregroundStyle(EbbTheme.orange).lineLimit(3).help(error).textSelection(.enabled)
            }
            if let path = receipt.remainderLocation {
                detail("Recorded remainder location", path)
            }
            if receipt.hasReceiptWarning {
                Text(receipt.restored ? "The file is back. This session holds its restore record." : "Use Finder to inspect this item. Its history record could not be saved.")
                    .font(EbbTheme.body).foregroundStyle(EbbTheme.orange).fixedSize(horizontal: false, vertical: true)
            }
            if let notice = store.currentRestoreNotice,
               notice.result.operation.id == (receipt.operation.action == "undo" ? receipt.id : "undo-" + receipt.id),
               notice.result.operation.path == receipt.operation.path {
                if !notice.result.receiptSaved && !receipt.hasReceiptWarning {
                    Text("The file is back. This session holds its restore record.")
                        .font(EbbTheme.body).foregroundStyle(EbbTheme.orange)
                }
                if notice.result.needsScan {
                    Text("Scan again to refresh space totals.").font(EbbTheme.body).foregroundStyle(EbbTheme.orange)
                        .help(notice.result.scanError ?? "")
                }
            }
        }
    }

    private func details(_ receipt: OperationReceipt) -> some View {
        DisclosureGroup("Record details", isExpanded: $showDetails) {
            VStack(alignment: .leading, spacing: 14) {
                detail("Action", receipt.actionTitle)
                detail("Record", receipt.id)
                detail("Review", receipt.operation.planId)
                if let context = receipt.operation.appContext {
                    detail("Recorded application", context.name)
                    if let identifier = context.identifier, !identifier.isEmpty { detail("Recorded identifier", identifier) }
                    if let label = context.serviceLabel, !label.isEmpty {
                        detail("Recorded service label", label)
                        if let program = context.program, !program.isEmpty { detail("Recorded program", program) }
                    } else if let program = context.program, !program.isEmpty {
                        detail("Recorded connection", program)
                    }
                }
                if let path = receipt.operation.trashUrl, !path.isEmpty { detail("Recorded Trash location", path) }
                if let error = receipt.operation.error, !error.isEmpty { detail("Reported error", error) }
                if let error = receipt.operation.logError, !error.isEmpty { detail("History error", error) }
            }.padding(.top, 14)
        }.font(EbbTheme.caption)
    }

    private var actions: some View {
        HStack(spacing: 10) {
            if let receipt {
                if receipt.restored && !receipt.operation.path.isEmpty {
                    Button("Show file") { store.reveal(receipt.operation.path) }
                } else if let remaining = receipt.remainderLocation {
                    Button("Show remainder in Finder") { store.reveal(remaining) }
                        .accessibilityHint(remaining)
                } else if let trash = receipt.trashLocation {
                    Button("Show in Trash") { store.reveal(trash) }
                }
                Spacer(minLength: 0)
                if history.restoring == receipt.operation {
                    ProgressView("Putting back…").controlSize(.small)
                } else if receipt.canRestore, let client = store.client {
                    Button { Task { await store.restoreReceipt(receipt, from: client) } } label: { Label("Put back", systemImage: "arrow.uturn.backward") }
                        .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.working || !history.canRestore(receipt, client: client))
                        .help(store.cleaning ? "Wait while ebb finishes updating after cleanup." : "Restore this item to its original location.")
                }
            }
        }.font(EbbTheme.caption).padding(.horizontal, 18).frame(maxWidth: .infinity)
    }
    private func detail(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.muted)
            Text(value.isEmpty ? "—" : value).font(EbbTheme.caption).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func explanation(_ receipt: OperationReceipt) -> String {
        if receipt.operation.result == "refused" { return "The cleanup skipped this item." }
        if receipt.operation.result == "failed", receipt.operation.trashOutcome?.didRemoveItems == true {
            return "Some reviewed items were permanently removed. See the recorded results for details."
        }
        if receipt.operation.result != "done" { return "The cleanup could not finish for this item." }
        if receipt.restored { return "Back at its original location." }
        if receipt.canRestore { return "Put this item back from the Trash. Existing files stay in place." }
        if receipt.trashLocation != nil { return "Open the Trash in Finder to check whether this item can be put back." }
        if receipt.operation.action == "delete" || receipt.operation.action == "empty-trash" { return "This action permanently removed the files." }
        return "See the record details for this action."
    }
}
