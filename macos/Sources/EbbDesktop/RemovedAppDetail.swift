import EbbCore
import SwiftUI

struct RemovedAppDetail: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var inspection: AppInspectionState
    let entry: RemovedAppEntry
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsIdentity = false
    @State private var evidencePage: AppInspectionEvidencePage?
    @FocusState private var evidenceFocus: AppInspectionEvidencePage?

    init(store: EbbStore, entry: RemovedAppEntry) {
        self.store = store; self.entry = entry; inspection = store.appInspection
    }
    private var app: ApplicationMetadata { entry.application }
    private var phase: AppInspectionPhase {
        guard let checked = inspection.presenceSelection, checked.candidate == entry.id,
              checked.session == store.removedApps.session?.id,
              inspection.phase.path?.utf8.elementsEqual(app.path.utf8) == true else { return .idle }
        return inspection.phase
    }
    private var selection: Set<String> { inspection.selected.intersection(phase.displayed?.inventory.removablePaths ?? []) }
    private var selectedBytes: UInt64 { phase.displayed?.inventory.bytes(in: selection) ?? 0 }
    private var current: Bool { store.removedApps.selection?.candidate == entry.id }
    private var focusedHelper: RemovedAppHelper? {
        guard let helper = store.removedApps.helper, helper.candidateID == entry.id else { return nil }
        return helper
    }

    var body: some View {
        AppInspectionDetailSurface(keptReport: evidencePage == nil ? nil : phase.displayed?.report, evidencePage: evidencePage,
                                   clearedSelections: phase.displayed?.clearedSelections ?? [],
                                   isCurrent: current && phase.ready != nil, onClose: {
            let page = evidencePage
            showEvidence(nil)
            evidenceFocus = page
        }) {
            AppFileEvidenceWorkspace(inventory: phase.displayed?.inventory,
                isCurrent: current && phase.ready != nil && !store.working && store.client != nil,
                draft: .init(selected: selection, change: changeEvidenceSelection),
                helpers: .init(store: store, appPath: app.path, appName: app.name, context: .earlier(identifier: app.bundleId)),
                check: evidenceCheck, files: fileWorkspace)
        }.onChange(of: entry.id) { _ in showsIdentity = false; evidencePage = nil }
            .onChange(of: phase.displayed == nil) { missing in if missing { evidencePage = nil } }
            .onChange(of: phase.displayed?.selectionChangeNotice == nil) { missing in
                if missing, evidencePage == .selectionChanges { showEvidence(nil) }
            }
    }

    private var ownsWorkspace: Bool { current && store.section == .apps && store.appsState.page == .leftovers }
    private var canRecheck: Bool { ownsWorkspace && !phase.isBusy && store.canInspectRemovedApplication(entry) }

    private var evidenceCheck: AppFileEvidenceCheck? {
        guard let displayed = phase.displayed else { return nil }
        return AppFileEvidenceCheck(result: displayed, isCurrent: current && phase.ready != nil, isChecking: phase.isBusy,
            refresh: canRecheck ? {
                guard canRecheck, phase.displayed?.id == displayed.id else { return false }
                return store.inspectRemovedApplication(entry, force: true)
            } : nil,
            stop: ownsWorkspace && phase.canStop ? {
                guard ownsWorkspace, phase.canStop, phase.displayed?.id == displayed.id else { return }
                inspection.stopCheck()
            } : nil, failureDetails: phase.failureDetails, showChanges: { showEvidence(.selectionChanges) })
    }

    private func changeEvidenceSelection(_ node: AppFileNode, _ included: Bool) {
        guard current, store.section == .apps, store.appsState.page == .leftovers,
              !store.working, store.reviewPlan == nil, store.client != nil, let ready = phase.ready, ready.expires > Date(),
              let next = ready.inventory.changingSelection(inspection.selected, file: node, included: included) else { return }
        inspection.selected = next
    }

    private func fileWorkspace(covered: Bool, inspect: @escaping (AppFileEvidenceRoute) -> Void, openHelpers: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            header(openHelpers: openHelpers)
            Divider()
            statusLine
            Divider().opacity(0.5)
            if let helper = focusedHelper {
                helperLine(helper)
                Divider().opacity(0.5)
            }
            if let displayed = phase.displayed {
                AppFilesOutline(inventory: displayed.inventory, selection: $inspection.selected, reveal: store.reveal,
                                selectionEnabled: current && phase.ready != nil && !store.working && store.client != nil,
                                covered: covered, inspect: inspect)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                AppInspectionPlaceholder(title: placeholderTitle, message: placeholderMessage, showsDetails: { if case .failed = phase { true } else { false } }())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }
    }

    private func helperLine(_ helper: RemovedAppHelper) -> some View {
        let message = helperMessage(helper)
        let canReview = helperRequest(helper) != nil
        return HStack(spacing: 12) {
            Image(systemName: "doc.text.magnifyingglass").foregroundStyle(EbbTheme.tide).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(URL(fileURLWithPath: helper.item.path).lastPathComponent)
                    .font(EbbTheme.body.weight(.medium)).lineLimit(1).truncationMode(.middle).help(helper.item.path)
                Text(message).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1).help(message)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if canReview {
                Button("Review helper file…") {
                    Task {
                        guard !Task.isCancelled, let request = helperRequest(helper) else { return }
                        await store.plan(request)
                    }
                }.fixedSize()
            }
        }.padding(.horizontal, 22).frame(height: 60)
            .background(EbbTheme.panel)
    }

    private func helperRequest(_ helper: RemovedAppHelper) -> PlanRequest? {
        guard store.section == .apps, store.appsState.page == .leftovers, !store.working, store.client != nil,
              current, store.removedApps.selected?.id == entry.id, focusedHelper == helper,
              let presence = store.removedApps.selection, presence.session == helper.sessionID,
              inspection.presenceSelection == presence, let ready = phase.ready else { return nil }
        return helper.review(in: ready)
    }

    private func helperMessage(_ helper: RemovedAppHelper) -> String {
        guard current, let ready = phase.ready else {
            return phase.isBusy ? "Checking this configuration…" : "Check the earlier app for a current result."
        }
        guard let location = helper.location(in: ready.report) else {
            return "This check didn’t list the configuration."
        }
        if !location.canSelectForRemoval {
            return location.keptBecause ?? location.reason ?? "This configuration stays in place."
        }
        return helper.review(in: ready) != nil ? "Available for individual Trash review." :
            "The current check doesn’t match the original configuration."
    }

    private func header(openHelpers: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                InstalledAppIcon(path: app.path, name: app.name, size: 54, revision: app.metadataRevision ?? app.version, bundleID: app.bundleId, cachedOnly: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.name).font(EbbTheme.title).lineLimit(2).truncationMode(.middle)
                        .fixedSize(horizontal: false, vertical: true).help(app.name)
                    Text(app.version.map { "Last observed · " + $0 } ?? "Earlier app observation")
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1).truncationMode(.middle)
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 5) {
                    Text(phase.displayed?.reviewableBytes.map(DiskFormat.bytes) ?? "—")
                        .font(EbbTheme.number).fixedSize()
                    Text(phase.displayed == nil ? "Not checked" : phase.ready == nil ? "Earlier check" : "Reviewable data")
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                }.frame(width: 145, alignment: .trailing)
            }.frame(height: AppWorkspaceMetrics.identityHeight)
            HStack(spacing: 8) {
                Button("Earlier location") { store.reveal(URL(fileURLWithPath: app.path).deletingLastPathComponent().path) }
                Button("App details") { showsIdentity = true }
                    .popover(isPresented: $showsIdentity) { RemovedAppIdentityPopover(entry: entry) }
                AppBackgroundHelpersButton(context: .earlier(identifier: app.bundleId), open: openHelpers)
                Spacer(minLength: 0)
                Button("Forget this app") { Task { await store.dismissRemovedApplication(entry) } }
                    .help("Keep its files and remove this app from the watch list")
                    .disabled(!store.applicationObservationMayRead || store.removedApps.isRequesting)
            }.font(.system(size: 13)).frame(height: 24)
        }.padding(22)
    }

    private var statusLine: some View {
        HStack(spacing: 10) {
            ZStack {
                Image(systemName: "checkmark.circle").opacity(phase.isBusy || phase.ready == nil ? 0 : 1)
                if phase.isBusy { ProgressView().controlSize(.small) }
            }.frame(width: 14, height: 14).foregroundStyle(EbbTheme.green)
            VStack(alignment: .leading, spacing: 1) {
                Text(statusTitle).font(.system(size: 14, weight: .medium)).lineLimit(1).help(statusTitle)
                if let check = evidenceCheck {
                    let date = check.result.receivedAt
                    let moment = Calendar.current.isDateInToday(date)
                        ? date.formatted(date: .omitted, time: .shortened)
                        : date.formatted(date: .numeric, time: .omitted)
                    Text((check.isCurrent ? "Last check · " : "Earlier check · ") + moment)
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                        .help(check.timestamp).accessibilityLabel(check.timestamp)
                }
                if let notice = phase.displayed?.selectionChangeNotice {
                    AppSelectionChangesLink(title: notice, focus: $evidenceFocus) { showEvidence(.selectionChanges) }
                }
            }
            Spacer(minLength: 8)
            if let message = phase.failureDetails { AppInspectionFailureDetails(message: message) }
            Group {
                if phase.isBusy { Button("Stop") { inspection.stopCheck() }.disabled(!phase.canStop) }
                else { Button("Check again") { store.inspectRemovedApplication(entry, force: true) }.disabled(!canRecheck) }
            }.frame(width: 98, alignment: .trailing)
            if let ready = phase.displayed, !ready.inventory.removablePaths.isEmpty {
                AppSelectionButton(inventory: ready.inventory, selection: selection,
                                   canSelect: ownsWorkspace && phase.ready != nil && !store.working && store.client != nil) { preset in
                    guard ownsWorkspace, !store.working, store.reviewPlan == nil, store.client != nil,
                          let live = phase.ready, live.id == ready.id, live.expires > Date() else { return }
                    inspection.selected = preset?.paths(in: live.inventory) ?? []
                }
            }
        }.padding(.horizontal, 22).frame(height: 54)
    }
    private func showEvidence(_ page: AppInspectionEvidencePage?) {
        EbbMotion.disclose(reduceMotion: reduceMotion) { evidencePage = page }
    }

    private var selectionHint: String {
        guard current, let ready = phase.ready else { return "Check current files before choosing what to remove" }
        if let empty = ready.emptyReviewMessage { return empty }
        return selection.isEmpty ? "Choose the files you want to review" : "Selected files move to Trash · Undo is available"
    }

    private var footer: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text((phase.ready == nil && phase.displayed != nil ? "Previous selection · " : "") + "\(selection.count.formatted()) selected · \(DiskFormat.bytes(selectedBytes))")
                    .font(.system(size: 15, weight: .semibold)).monospacedDigit()
                Text(selectionHint)
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(2)
                if let result = phase.displayed, result.keptCount > 0 || !result.report.complete || !result.report.issues.isEmpty {
                    AppInspectionReviewEvidence(result: result, focus: $evidenceFocus) { showEvidence($0) }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button("Review selected files…") { review() }
                .buttonStyle(.borderedProminent).controlSize(.large).tint(EbbTheme.tideFill)
                .disabled(!current || phase.ready == nil || selection.isEmpty || store.working || store.client == nil)
        }.padding(.horizontal, 20).frame(height: 88).background(EbbTheme.panel)
    }
    private func review() {
        guard ownsWorkspace, let owner = store.client, let ready = phase.ready, !selection.isEmpty else { return }
        let request = PlanRequest(app: app.path, appPaths: selection.sorted(), appInspection: ready.id, source: "native-left-behind")
        Task {
            guard !Task.isCancelled, store.client === owner, ownsWorkspace, ready.expires > Date() else { return }
            await store.plan(request)
        }
    }
    private var statusTitle: String {
        if !entry.canCheck { return "Earlier app location needs a check" }
        switch phase {
        case .idle: return "Check current files before removal"
        case .checking, .refreshing: return "Checking remaining files…"
        case .cancelling: return "Stopping check…"
        case .stopped(_, let previous, let confirmation): return confirmation.title(hasEarlierCheck: previous != nil)
        case .ready(let ready): return ready.report.complete ? "Files checked" : "Some locations are kept"
        case .expired: return "Check again before removal"
        case .refreshFailed: return "Check failed · earlier results"
        case .failed, .catalogueChanged: return "Couldn’t check these files"
        }
    }
    private var placeholderTitle: String {
        if !entry.canCheck { return "The earlier location is unavailable" }
        switch phase { case .checking, .refreshing: return "Checking remaining files"; case .failed: return "Check unavailable"; case .cancelling: return "Stopping check"; default: return "Review remaining files" }
    }
    private var placeholderMessage: String {
        if !entry.canCheck { return "Use Check now to read app locations again. Your files are kept." }
        if case .failed(_, let message) = phase { return message }
        if case .stopped = phase { return "Use Check again when you’re ready to check these files." }
        return "Only current, reviewable files appear here. Shared or uncertain locations stay kept."
    }
}
