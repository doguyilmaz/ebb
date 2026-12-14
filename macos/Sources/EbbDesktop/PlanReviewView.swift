import AppKit
import EbbCore
import SwiftUI

struct PlanReviewView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var duplicateChoices: DuplicateChoices
    let plan: Plan
    let approveOnly: Bool
    private let actions: PlanActionSummary
    private let applicationItem: PlanItem?
    private let retainedApplication: String?
    private let locations: [Int: String]
    private let keeperLocation: String?
    private let duplicateKeepers: FilePathSet?
    private let spellings: [FilePathKey: String]
    private let expiration: Date?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var input = WindowKeyboardInput.State()
    @State private var confirmed = false
    @State private var running = false
    @State private var discarding = false
    @State private var finished = false
    @State private var invalidReview = false
    @State private var duplicateReviewIssue: DuplicateReviewIssue?
    @State private var appReviewRejection: String?
    @State private var deadlineReached = false
    @State private var expirationCheck = 0
    @State private var sourceChanged = false
    @State private var savedLocationIssue: SavedLocationIssue?
    @State private var checkingSavedLocation: Bool
    @State private var execution: PlanExecutionOutcome?
    @State private var resultRows: PlanReviewResults?
    @State private var resultClient: EbbClient?
    @State private var error: String?
    @State private var details: Details?
    @State private var itemQuery = ""
    @State private var backgroundFilter: PlanReviewFilter?
    @FocusState private var focusedDetailButton: Int?
    @FocusState private var focusedTrashResult: String?
    @State private var showingKeptCopies = false
    @FocusState private var duplicateScopeFocused: Bool?
    @State private var appReviewPage: PlanAppReviewPage?
    @FocusState private var appReviewFocused: PlanAppReviewPage?
    @State private var showingExecutionIssue = false
    @State private var resultScope: PlanReviewResults.Scope = .all

    private enum Details {
        case item(Int)
        case trashResult(EbbCore.Operation, TrashOutcome)
    }

    private struct ItemListScope: Hashable {
        let query: String?
        let resultScope: PlanReviewResults.Scope
    }

    init(store: EbbStore, plan: Plan, approveOnly: Bool) {
        self.store = store
        duplicateChoices = store.duplicateChoices
        self.plan = plan
        self.approveOnly = approveOnly
        _savedLocationIssue = State(initialValue: store.currentSavedLocationIssue)
        _checkingSavedLocation = State(initialValue: store.liveScan.checkingSavedLocation)
        expiration = plan.expirationDate
        actions = PlanActionSummary(plan: plan)
        applicationItem = plan.appReview.flatMap { scope in
            plan.items.first { $0.path.utf8.elementsEqual(scope.path.utf8) }
        }
        retainedApplication = approveOnly ? nil : plan.retainedApplicationName
        locations = PlanReviewLocations.labels(for: plan.items, keeping: plan.duplicateKeepPaths)
        spellings = PlanReviewLocations.spellingLabels(for: plan.items, keeping: plan.duplicateKeepPaths)
        duplicateKeepers = plan.recordedDuplicateKeeperPaths.map { FilePathSet($0) }
        keeperLocation = plan.duplicateKeepPaths.count == 1
            ? plan.duplicateKeepPaths.first.map { PlanReviewLocations.keeperLabel(for: $0, alongside: plan.items) }
            : nil
    }

    private var result: PlanResult? { execution?.result }

    private var summaryBytes: UInt64? {
        guard let result else { return actions.sizeIsKnown ? plan.bytes : nil }
        return result.ops.contains { $0.result == "done" && $0.trashOutcome?.sizeUnestimated == true } ? nil : result.freed
    }

    private var appRemoval: Bool { plan.source == "native-apps" }
    private var appReset: Bool { plan.source == "native-app-reset" }
    private var finderRemoval: PlanItem? {
        guard !approveOnly, actions.runnableCount == 0, let applicationItem,
              applicationItem.blocked == nil, applicationItem.action.kind == "manual" else { return nil }
        return applicationItem
    }
    private var approvedElsewhere: Bool { approveOnly && plan.approved }
    private var busy: Bool { running || discarding }
    private var reviewExpired: Bool { deadlineReached || (expiration ?? .distantPast) <= Date() }
    private var readingDetails: Bool { details != nil }
    private var locationIssue: SavedLocationIssue? {
        store.reviewLocationIssue(for: plan, observedIssue: savedLocationIssue, checking: checkingSavedLocation)
    }
    private var readingAppLocations: Bool { appReviewPage == .outside }
    private var readingKeptLocations: Bool { showingKeptCopies || readingAppLocations }
    private var duplicatePreviewChanged: Bool { duplicateChoices.previewInvalidatedReview(plan) }
    private var canOfferConfirmation: Bool {
        !busy && !finished && !approvedElsewhere && !readingDetails && !readingKeptLocations && !store.cleaning && !invalidReview &&
            appReviewRejection == nil && !sourceChanged && locationIssue == nil && !duplicatePreviewChanged && !reviewExpired &&
            !searchIsPending && actions.runnableCount > 0
    }
    private func canConfirm(filter: PlanReviewFilter?) -> Bool {
        canOfferConfirmation && actions.actionsOutsideSearch(filter)?.blocksConfirmation != true && (!needsAcknowledgement || confirmed)
    }
    private var needsAcknowledgement: Bool { plan.needsApproval && (actions.needsCaution || approveOnly) }
    private var showsDuplicateScopes: Bool {
        !plan.duplicateKeepPaths.isEmpty && ((!finished && !approvedElsewhere) || result != nil)
    }
    private var onlyTrash: Bool { actions.movesToTrash && actions.runnableCount == plan.items.count }
    private var groupsActions: Bool { actions.tallies.count > 1 }
    private var searchSource: PlanReviewFilter.Source { resultRows.map(PlanReviewFilter.Source.results) ?? .plan(plan.items) }
    private var showsItemSearch: Bool {
        (!finished || resultRows != nil) &&
            (searchSource.count > 12 || (showsDuplicateScopes && plan.duplicateKeepPaths.count > 12))
    }
    private var searchQuery: String {
        showsItemSearch ? itemQuery.trimmingCharacters(in: .whitespacesAndNewlines) : ""
    }
    private var backgroundQuery: String? {
        let query = searchQuery
        return searchSource.count >= PlanReviewFilter.backgroundThreshold && !query.isEmpty ? query : nil
    }
    private var searchIsPending: Bool {
        guard let backgroundQuery else { return false }
        return backgroundFilter?.query != backgroundQuery
    }
    private var currentItemFilter: PlanReviewFilter? {
        backgroundQuery == nil ? PlanReviewFilter(query: searchQuery, source: searchSource) : backgroundFilter
    }
    private var titleContextHeight: CGFloat {
        if !plan.duplicateKeepPaths.isEmpty { return 26 }
        return plan.appReview != nil && !approveOnly ? PlanAppReviewHeader.height : 38
    }
    private var reviewHeight: CGFloat {
        let headings = groupsActions ? CGFloat(actions.tallies.count) * 28 : 0
        let singleAppItem = plan.appReview != nil && plan.items.count == 1 && !approveOnly
        let appEvidence: CGFloat = !singleAppItem ? 0 : plan.items.first?.appContext?.serviceLabel == nil ? 24 : 44
        let appIdentity = plan.appReview != nil && !approveOnly ? titleContextHeight - 38 : 0
        return min(640, 340 + CGFloat(max(1, plan.items.count)) * 110 + headings + appEvidence + appIdentity)
    }
    private var title: String {
        if finished {
            if approveOnly { return "Review approved" }
            if execution?.requiresAttention == true || resultRows?.attentionIndices.isEmpty == false {
                return "Cleanup needs attention"
            }
            return "Cleanup finished"
        }
        if approvedElsewhere {
            if reviewExpired { return "Review expired" }
            return locationIssue == nil ? "Waiting for the client" : "Review unavailable"
        }
        if !plan.duplicateKeepPaths.isEmpty { return "Review duplicate copies" }
        if !approveOnly, plan.appReview?.applicationMissing == true { return "Review files left behind" }
        return appReset ? "Review app data" : appRemoval ? "Review the removal" : "Review the cleanup"
    }
    private var subtitle: String {
        if finished {
            if approveOnly { return "The requesting client can now run this approved review." }
            if (result?.unprocessed ?? 0) > 0 { return "Cleanup stopped. Completed actions and unprocessed files are in the results." }
            if resultScope == .attention { return "These items need a closer look. Turn off Needs attention to see every result." }
            return result.flatMap(PlanActionSummary.outcomeHeadline) ?? "The result for each selected item is shown below."
        }
        if approvedElsewhere && !reviewExpired {
            return locationIssue == nil ? "This review is approved. The requesting client can run it until it expires." :
                "The requesting client needs a new review for this location."
        }
        return approveOnly ? "Approval lets the requesting client run these actions. Every item is checked again first." : "Check the files and locations before anything changes."
    }

    var body: some View {
        ScrollViewReader { scroll in review(using: scroll) }
            .frame(width: 820, height: reviewHeight).font(.system(size: 14)).foregroundStyle(EbbTheme.ink)
            .background(EbbTheme.paper).buttonStyle(EbbButtonStyle())
            .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
            .interactiveDismissDisabled(busy || readingDetails || readingKeptLocations || showingExecutionIssue)
            .task(id: expirationCheck) { await observeExpiration() }
            .onReceive(store.liveScan.$savedLocationIssue) { issue in
                savedLocationIssue = issue
            }
            .onReceive(store.liveScan.$checkingSavedLocation.removeDuplicates()) { checkingSavedLocation = $0 }
            .onChange(of: locationIssue) { issue in
                if let issue, !issue.isChecking { confirmed = false }
            }
            .onChange(of: duplicatePreviewChanged) { if $0 { confirmed = false } }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemClockDidChange).receive(on: DispatchQueue.main)) { _ in
                expirationCheck &+= 1
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                expirationCheck &+= 1
            }
            .onExitCommand {
                if showingExecutionIssue { showingExecutionIssue = false }
                else if readingDetails { closeDetails() }
                else if showingKeptCopies { selectDuplicateScope(false) }
                else if readingAppLocations { selectAppReviewPage(.items) }
                else if !busy { cancel() }
            }
    }

    private func review(using scroll: ScrollViewProxy) -> some View {
        let query = searchQuery
        let requestedQuery = backgroundQuery
        let source = searchSource
        let searchingResults = resultRows != nil
        let filter = currentItemFilter
        let searching = searchIsPending
        let unavailableActions = filter.map { filtered in
            Set(actions.itemIndices.keys.filter { filtered.groups[$0] == nil })
        } ?? []
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(EbbTheme.display).tracking(-0.65).accessibilityAddTraits(.isHeader)
                Group {
                    if !finished, !approveOnly, let scope = plan.appReview {
                        PlanAppReviewHeader(scope: scope,
                            applicationItem: applicationItem,
                            itemCount: plan.items.count, page: appReviewPage ?? .items,
                            unavailable: busy || readingDetails, focus: $appReviewFocused,
                            select: selectAppReviewPage, requiresFreshCheck: appReviewRejection != nil,
                            showsKeyboardFocus: input.usesKeyboard)
                            .accessibilityHidden(readingDetails)
                    } else if !finished, let retainedApplication {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("The app stays installed. Review the selected data below.")
                                .fontWeight(.medium)
                            Text(retainedApplication).foregroundStyle(EbbTheme.secondary)
                                .lineLimit(1).truncationMode(.middle).help(retainedApplication)
                        }
                        .accessibilityElement(children: .combine)
                    } else if finished, result != nil, !approveOnly, let scope = plan.appReview, !scope.outside.isEmpty {
                        HStack(spacing: 12) {
                            Text(subtitle).foregroundStyle(EbbTheme.secondary).lineLimit(2)
                            Spacer(minLength: 0)
                            Button(readingAppLocations ? "Back to results" : "Outside this review (\(scope.outside.count.formatted()))") {
                                selectAppReviewPage(readingAppLocations ? .items : .outside)
                            }
                            .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).fixedSize()
                            .disabled(busy || readingDetails)
                        }
                    } else {
                        Text(subtitle).foregroundStyle(EbbTheme.secondary).lineLimit(2)
                    }
                }
                .font(EbbTheme.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: finished && plan.duplicateKeepPaths.isEmpty ? 38 : titleContextHeight, alignment: .topLeading)
            }
            .padding(.horizontal, 24)
            .padding(.top, 19)
            .padding(.bottom, 10)

            Group {
                if showsDuplicateScopes {
                    DuplicatePlanScopeBar(itemCount: plan.items.count, movesToTrash: onlyTrash,
                                          keptCount: plan.duplicateKeepPaths.count, keeperLocation: keeperLocation,
                                          keeperPath: keeperLocation == nil ? nil : plan.duplicateKeepPaths.first,
                                          primaryKeeperCount: duplicateKeepers?.count,
                                          bytes: result?.freed ?? plan.bytes, completedTallies: resultRows?.tallies,
                                          showingKept: showingKeptCopies, disabled: busy || readingDetails,
                                          focus: $duplicateScopeFocused, select: selectDuplicateScope)
                    .accessibilityHidden(readingDetails)
                } else {
                    PlanReviewSummary(tallies: resultRows?.tallies ?? actions.tallies,
                                      bytes: summaryBytes, completed: result != nil,
                                      jump: groupsActions && result == nil ? { action in
                                          EbbMotion.disclose(reduceMotion: reduceMotion) { scroll.scrollTo(action, anchor: .top) }
                                      } : nil, jumpDisabled: busy || readingDetails || readingAppLocations || searching,
                                      unavailableActions: unavailableActions,
                                      selectOutcome: resultRows.map { $0.outcomeIndices.count > 1 } == true ? { outcome in
                                          resultScope = resultScope.outcome == outcome ? .all : .outcome(outcome)
                                      } : nil, selectedOutcome: resultScope.outcome,
                                      availableOutcomes: resultRows.map { Set($0.outcomeIndices.keys) } ?? [])
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
            VStack(spacing: 0) {
                ZStack {
                    items(matching: filter, searching: searching)
                        .opacity(readingKeptLocations ? 0 : 1)
                        .allowsHitTesting(!readingKeptLocations)
                        .disabled(readingKeptLocations)
                        .accessibilityHidden(readingKeptLocations)
                    if showsDuplicateScopes {
                        DuplicatePlanKeptCopies(paths: plan.duplicateKeepPaths, keepers: duplicateKeepers, spellings: spellings,
                                                showsSearch: showsItemSearch || plan.duplicateKeepPaths.count > 12,
                                                visible: showingKeptCopies, disabled: busy, recorded: result != nil)
                            .opacity(showingKeptCopies ? 1 : 0)
                            .allowsHitTesting(showingKeptCopies)
                            .disabled(!showingKeptCopies)
                            .accessibilityHidden(!showingKeptCopies)
                    }
                    if appReviewPage != nil, let scope = plan.appReview {
                        PlanKeptLocationsView(appLocations: scope.outside, visible: readingAppLocations)
                            .opacity(readingAppLocations ? 1 : 0)
                            .allowsHitTesting(readingAppLocations)
                            .disabled(!readingAppLocations)
                            .accessibilityHidden(!readingAppLocations)
                    }
                }
                .frame(maxHeight: .infinity)
                reviewFooter(filter: filter, searchIsActive: !query.isEmpty)
            }
            .opacity(readingDetails ? 0 : 1)
            .allowsHitTesting(!readingDetails)
            .disabled(readingDetails)
            .accessibilityHidden(readingDetails)
            .overlay {
                switch details {
                case .item(let index):
                    let unprocessed = result.map { index >= (plan.items.count - $0.unprocessed) } ?? false
                    PlanItemDetails(item: plan.items[index], unprocessed: unprocessed, reviewing: !finished && result == nil,
                                    keeperRecordIsConsistent: plan.duplicateKeepPaths.isEmpty || duplicateKeepers != nil,
                                    spellings: spellings, onClose: closeDetails)
                        .transition(.opacity)
                case .trashResult(let operation, let outcome):
                    TrashResultDetails(operation: operation, outcome: outcome, onClose: closeDetails)
                        .transition(.opacity)
                case nil:
                    EmptyView()
                }
            }
        }.task(id: requestedQuery) {
            guard let requestedQuery else {
                guard backgroundQuery == nil else { return }
                backgroundFilter = nil
                return
            }
            if let result = await PlanReviewFilter.searchInBackground(query: requestedQuery, source: source),
               !Task.isCancelled, backgroundQuery == requestedQuery, searchingResults == (resultRows != nil) {
                backgroundFilter = result
            }
        }
    }

    @ViewBuilder private func reviewFooter(filter: PlanReviewFilter?, searchIsActive: Bool) -> some View {
        WorkspaceDivider()
        VStack(alignment: .leading, spacing: 12) {
            Group {
                if running {
                    OperationProgressView(state: store.liveOperations, cleanup: true)
                } else if discarding {
                    Text("Discarding review…")
                } else if let duplicateReviewIssue {
                    Label(duplicateReviewIssue.message, systemImage: "exclamationmark.circle").foregroundStyle(EbbTheme.warning)
                } else if let error {
                    Text(error).foregroundStyle(EbbTheme.orange).textSelection(.enabled).help(error)
                } else if let reason = appReviewRejection {
                    Label("This review is out of date. 0 files moved. Check this app’s files again.",
                          systemImage: "exclamationmark.circle")
                        .foregroundStyle(EbbTheme.warning).help(reason).accessibilityHint(reason)
                } else if let message = execution?.attentionMessage {
                    HStack(spacing: 12) {
                        Text("Cleanup needs attention. Completed actions stay completed.")
                        Button("Details") { showingExecutionIssue = true }
                            .popover(isPresented: $showingExecutionIssue) {
                                CleanupIssueDetails(message: message).onExitCommand { showingExecutionIssue = false }
                            }
                    }.foregroundStyle(EbbTheme.orange)
                } else if !finished && reviewExpired {
                    Label(expiration == nil ? "This review is unavailable. Prepare a new review." :
                            approveOnly ? "Review expired. The requesting client can prepare a new review." :
                            "Review expired. Close it and prepare a new review from your selection.",
                          systemImage: "clock")
                        .foregroundStyle(EbbTheme.warning)
                } else if readingAppLocations && finished {
                    Text("These locations weren’t part of this cleanup.")
                } else if showingKeptCopies && result != nil {
                    Text("These locations come from the review. The cleanup left them out.")
                } else if let result {
                    Text(PlanActionSummary.completionNote(for: result))
                } else if let locationIssue, !finished {
                    Label(PlanReviewError.location(locationIssue).localizedDescription, systemImage: "externaldrive.badge.exclamationmark")
                        .foregroundStyle(EbbTheme.warning).help(locationIssue.root)
                } else if duplicatePreviewChanged && !finished {
                    Label(PlanReviewError.duplicatePreviewChanged.localizedDescription, systemImage: "exclamationmark.circle")
                        .foregroundStyle(EbbTheme.warning)
                } else if approvedElsewhere || (finished && approveOnly) {
                    Text("No files changed here. The requesting client can run the approved review.")
                } else if showingKeptCopies {
                    Text(onlyTrash ? "These copies stay where they are. Open To Trash to review the copies that will move." :
                            "These copies stay where they are. Open In review to check the proposed actions.")
                } else if readingAppLocations {
                    Text(actions.runnableCount == 0 ? "These locations stay in place. Return to Review items to see the app outcome." :
                         "These locations stay in place. Return to Review items to confirm the proposed actions.")
                } else if finderRemoval != nil {
                    Text("The app stays installed. Finder can ask for the permission needed to remove it.")
                } else if let note = actions.recoveryNote {
                    Text(note).foregroundStyle(actions.needsCaution ? EbbTheme.warning : EbbTheme.secondary)
                } else {
                    PlanReviewConsequences(effects: actions.mixedRecoveryEffects)
                }
            }.font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 36, alignment: .leading)

            if needsAcknowledgement && actions.runnableCount > 0 && !finished && !approvedElsewhere {
                HStack(spacing: 10) {
                    Toggle(actions.acknowledgement, isOn: $confirmed)
                        .toggleStyle(.checkbox).lineLimit(2)
                        .disabled(busy || readingKeptLocations || reviewExpired || invalidReview || appReviewRejection != nil ||
                                  sourceChanged || locationIssue != nil || duplicatePreviewChanged || searchIsPending ||
                                  actions.actionsOutsideSearch(filter)?.blocksConfirmation == true)
                    Spacer(minLength: 0)
                }.frame(height: 36)
            }

            HStack(spacing: 8) {
                if !finished && closes {
                    Button("Discard review") { Task { await discard() } }
                        .disabled(busy || !canDiscard)
                        .help("Forget this review. Files and your selections stay unchanged.")
                } else if !finished {
                    Button("Keep for later") { dismiss() }
                        .buttonStyle(EbbButtonStyle(tone: .quiet)).disabled(busy)
                        .help("Close without changing anything. The prepared review stays in Saved reviews until it expires.")
                }
                if !finished && locationIssue == nil && searchIsPending && !readingKeptLocations {
                    Text("Checking hidden actions…").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                    clearItemSearch(requiredForConfirmation: false)
                } else if canOfferConfirmation, let hidden = actions.actionsOutsideSearch(filter) {
                    Text(hiddenActionsMessage(hidden)).font(EbbTheme.caption).lineLimit(2).layoutPriority(1)
                        .foregroundStyle(hidden.blocksConfirmation ? EbbTheme.warning : EbbTheme.secondary)
                        .padding(.trailing, 8)
                    clearItemSearch(requiredForConfirmation: hidden.blocksConfirmation)
                }
                Spacer(minLength: 0)
                Button(closes ? "Close" : "Cancel", action: cancel).disabled(busy).help(closes ? "" : "Nothing changes. Your selection stays as it is.")
                if let scope = plan.appReview, appReviewRejection != nil {
                    Button(scope.applicationMissing ? "Back to Left behind" : "Back to Apps") {
                        store.showApplicationFromReview(scope, earlierBundleId: applicationItem?.appContext?.identifier)
                        dismiss()
                    }.disabled(busy || store.working)
                } else if !finished && (duplicateReviewIssue != nil || duplicatePreviewChanged || plan.folderLocation != nil && (locationIssue != nil || invalidReview)) {
                    Button("Back to Duplicates") {
                        store.duplicateMode = .exact
                        store.section = .duplicates
                        dismiss()
                    }.disabled(busy || store.working)
                } else if let locationIssue, !locationIssue.isChecking, !finished, !reviewExpired, !invalidReview {
                    if !approvedElsewhere && store.canRecheckReviewLocation(for: plan, issue: locationIssue) {
                        SavedLocationRetryButton(live: store.liveScan) {
                            guard !busy, !store.working, plan.isUnexpired, store.reviewPlan?.id == plan.id,
                                  store.canRecheckReviewLocation(for: plan, issue: locationIssue) else { return }
                            store.recheckSavedLocation()
                        }.disabled(busy || store.working || store.client == nil)
                            .accessibilityIdentifier("review.location.recheck")
                    }
                    Button("Choose location…") {
                        store.reviewLocationOwner = store.client
                        dismiss()
                    }.disabled(busy || store.working || store.client == nil)
                } else if sourceChanged {
                    Button("Scan current location") {
                        let client = store.client
                        dismiss()
                        Task { if store.client === client { await store.scanCurrentLocation() } }
                    }
                    .disabled(busy || store.working)
                }
                if let result, let resultClient, let receipt = OperationReceipt.preferredResult(in: result) {
                    Button(receipt.canRestore ? "Open Removed files" : "Open cleanup history") {
                        if store.openCleanupHistory(for: result, from: resultClient) { dismiss() }
                    }.buttonStyle(EbbButtonStyle(tone: .primary))
                        .disabled(store.client !== resultClient)
                }
                if let finderRemoval, !finished, !readingKeptLocations, appReviewRejection == nil, locationIssue == nil,
                   !sourceChanged, !invalidReview, !reviewExpired {
                    Button("Show app in Finder") { store.reveal(finderRemoval.path) }
                        .buttonStyle(EbbButtonStyle(tone: .primary))
                        .disabled(busy)
                }
                if !finished && !approvedElsewhere && actions.runnableCount > 0 {
                    if actions.hasPermanentAction && !approveOnly {
                        PermanentActionButton(title: actions.actionTitle, enabled: canConfirm(filter: filter)) {
                            Task { await run() }
                        }.id(plan.id)
                    } else if !actions.needsCaution && !approveOnly && !searchIsActive && !readingKeptLocations {
                        confirmButton(filter: filter).keyboardShortcut(.defaultAction)
                    } else {
                        confirmButton(filter: filter)
                    }
                }
            }
        }.padding(20).background(EbbTheme.panel)
    }

    private func clearItemSearch(requiredForConfirmation: Bool) -> some View {
        Button(requiredForConfirmation ? "Show all to continue" : "Show all") { itemQuery = "" }
            .font(EbbTheme.caption).buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
            .accessibilityLabel("Show all items in the review")
            .accessibilityHint(requiredForConfirmation ? "Show all proposed actions before confirming." : "")
    }

    private func hiddenActionsMessage(_ hidden: PlanActionSummary.HiddenActions) -> String {
        if hidden.helperStops > 0 && hidden.withoutUndo == 0 {
            return "\(hidden.total.formatted()) hidden · " + (hidden.helperStops == 1 ? "helper may stop" : "helpers may stop")
        }
        guard hidden.withoutUndo > 0 else {
            return "\(hidden.total.formatted()) \(hidden.total == 1 ? "action" : "actions") outside search"
        }
        let consequence = hidden.withoutUndo == hidden.permanent
            ? "\(hidden.permanent.formatted())\u{00a0}permanent \(hidden.permanent == 1 ? "deletion" : "deletions")"
            : "\(hidden.withoutUndo.formatted())\u{00a0}without Undo"
        return "\(hidden.total.formatted()) hidden · \(consequence)"
    }

    private func items(matching filter: PlanReviewFilter?, searching: Bool) -> some View {
        let scope = ItemListScope(query: filter?.query, resultScope: resultScope)
        return VStack(spacing: 0) {
            if showingKeptCopies {
                Color.clear.frame(height: showsItemSearch ? 70 : 32).accessibilityHidden(true)
            } else {
                if showsItemSearch {
                    Group {
                        if readingDetails { Color.clear.accessibilityHidden(true) }
                        else { itemSearchBar(matching: filter, searching: searching) }
                    }.frame(height: 38)
                }
                columnHeadings(showingResult: result != nil)
            }
            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if let resultRows, let result {
                        if let indices = filter?.resultIndices(resultScope) ?? resultRows.scopedIndices(resultScope) {
                            resultList(indices, rows: resultRows, result: result, searching: searching)
                        } else {
                            resultList(resultRows.indices, rows: resultRows, result: result, searching: searching)
                        }
                    } else if plan.items.isEmpty {
                        Text("No files in this review").foregroundStyle(EbbTheme.secondary).padding(.vertical, 16)
                    } else if let filter, filter.indices.isEmpty {
                        Text("No matching files or locations").foregroundStyle(EbbTheme.secondary).padding(.vertical, 16)
                    } else if groupsActions {
                        let groups = filter?.groups ?? actions.itemIndices
                        let sizes = filter?.groupSizes ?? actions.groupSizes
                        ForEach(PlanReviewAction.allCases, id: \.self) { action in
                            if let indices = groups[action] {
                                Section {
                                    ForEach(indices, id: \.self) { index in
                                        itemRow(index, showsSafety: actions.uniformSafety == nil)
                                    }
                                } header: {
                                    actionHeading(action, count: indices.count, bytes: sizes[action], filtered: filter != nil).id(action)
                                }
                            }
                        }
                    } else if let filter {
                        ForEach(filter.indices, id: \.self) { index in
                            itemRow(index, showsSafety: actions.uniformSafety == nil)
                        }
                    } else {
                        ForEach(plan.items.indices, id: \.self) { index in
                            itemRow(index, showsSafety: actions.uniformSafety == nil)
                        }
                    }
                }
                .disabled(searching)
                .padding(.horizontal, 24)
                // A new result starts a new list. SwiftUI otherwise anchors
                // common rows while applying the filter and can move the clip.
                .id(scope)
                .background(RetainedScrollVisibility(visible: !readingDetails && !readingKeptLocations,
                    topOnChangeOf: scope).frame(width: 0, height: 0))
            }
            // The first result frame must render new outcome rows, even where
            // the plan used the same index for a proposed action.
            .id(result != nil)
            .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder private func resultList<Indices: RandomAccessCollection>(_ indices: Indices, rows: PlanReviewResults,
                                                                            result: PlanResult, searching: Bool) -> some View where Indices.Element == Int {
        if indices.isEmpty {
            Text(searching ? "Searching results…" : "No matching results")
                .foregroundStyle(EbbTheme.secondary).padding(.vertical, 16)
        } else {
            ForEach(indices, id: \.self) { index in
                switch rows[index] {
                case .receipt(let operation):
                    resultRow(operation, in: result)
                case .planned(let index, _, let unprocessed):
                    itemRow(index, showsSafety: !unprocessed, unprocessed: unprocessed)
                }
            }
        }
    }

    private func resultRow(_ operation: EbbCore.Operation, in result: PlanResult) -> some View {
        let openReceipt: (() -> Void)? = resultClient.flatMap { client in
            guard OperationReceipt(operation: operation, restored: false).isSavedResult(for: result.planId) else { return nil }
            return {
                if store.openCleanupHistory(for: result, selecting: operation, from: client) { dismiss() }
            }
        }
        let seeTrashResults = operation.trashOutcome.map { outcome in
            { EbbMotion.disclose(reduceMotion: reduceMotion) { details = .trashResult(operation, outcome) } }
        }
        return PlanResultRow(operation: operation, reveal: store.reveal, trashResultsFocus: $focusedTrashResult,
                            openReceipt: openReceipt, receiptUnavailable: store.client !== resultClient,
                            seeTrashResults: seeTrashResults)
    }

    private func itemSearchBar(matching filter: PlanReviewFilter?, searching: Bool) -> some View {
        let total = searchSource.count.formatted()
        let state: String
        if let resultRows {
            let resultCount = resultRows.scopedIndices(resultScope)?.count.formatted() ?? total
            let matchCount = filter?.resultIndices(resultScope).count
            state = searching ? "Searching results… · Showing previous rows" :
                matchCount.map { "\($0.formatted()) of \(resultCount) results" } ??
                    (resultScope == .attention ? "\(resultCount) of \(total) results" : "\(resultCount) results")
        } else {
            state = searching ? "Searching… · Showing previous items" :
                filter.map { "\($0.indices.count.formatted()) shown · All \(total) remain in this review" } ?? "\(total) items in review"
        }
        return HStack(spacing: 16) {
            EbbSearchField(prompt: resultRows == nil ? "Find a file or location" : "Find in results", text: $itemQuery)
                .frame(width: 248).disabled(busy)
            Spacer(minLength: 0)
            Text(state)
                .font(EbbTheme.caption).monospacedDigit().foregroundStyle(EbbTheme.secondary).lineLimit(1)
        }.padding(.horizontal, 24)
    }

    private func actionHeading(_ action: PlanReviewAction, count: Int, bytes: UInt64?, filtered: Bool) -> some View {
        HStack(spacing: 10) {
            Text(action.title).fontWeight(.semibold)
                .foregroundStyle(action.tone == .caution ? EbbTheme.warning : EbbTheme.ink)
            Text(filtered ? "\(count.formatted()) shown" : "\(count.formatted()) \(count == 1 ? "item" : "items")")
            Spacer(minLength: 0)
            if let bytes {
                Text("\(DiskFormat.bytes(bytes)) estimated")
            }
        }
        .font(EbbTheme.caption).monospacedDigit().foregroundStyle(EbbTheme.secondary)
        .padding(.horizontal, 10).frame(minHeight: 28)
        .background(EbbTheme.raised)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func itemRow(_ index: Int, showsSafety: Bool, unprocessed: Bool = false) -> some View {
        let item = plan.items[index]
        let location: String?
        if let label = spellings[FilePathKey(path: item.path)] {
            let folder = locations[index] ?? PlanItemPresentation(item: item).displayLocation
            location = [label, folder].compactMap { $0 }.joined(separator: " · ")
        } else {
            location = locations[index]
        }
        let title = PlanItemPresentation(item: item).title
        let detailAction = item.trashContents.isEmpty ? "Details" : "Review contents"
        let detailsLabel = location.map { "\(detailAction) for \(title), \($0)" } ?? "\(detailAction) for \(title)"
        return PlanReviewItemRow(item: item, showsSafety: showsSafety, showsEffect: actions.tallies.count > 1,
                                 unprocessed: unprocessed, shortLocation: location) {
            Button {
                EbbMotion.disclose(reduceMotion: reduceMotion) { details = .item(index) }
            } label: {
                Text(detailAction).padding(.horizontal, 3).foregroundStyle(EbbTheme.tide)
            }
            .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 4, focused: input.usesKeyboard && focusedDetailButton == index))
            .focused($focusedDetailButton, equals: index).modifier(QuietFocusStyle())
            .accessibilityLabel(detailsLabel)
            .accessibilityHint(item.path)
        }
    }

    private func closeDetails() {
        let previous = details
        EbbMotion.disclose(reduceMotion: reduceMotion) { details = nil }
        switch previous {
        case .item(let index): focusedDetailButton = index
        case .trashResult(let operation, _): focusedTrashResult = operation.id
        case nil: break
        }
    }

    private func selectDuplicateScope(_ kept: Bool) {
        showingKeptCopies = kept
        if !kept { duplicateScopeFocused = false }
    }

    private func selectAppReviewPage(_ page: PlanAppReviewPage) {
        guard !busy, !readingDetails, page != (appReviewPage ?? .items) else { return }
        appReviewPage = page
        if page == .items { appReviewFocused = .items }
    }

    private func columnHeadings(showingResult: Bool) -> some View {
        HStack(spacing: PlanReviewColumns.gap) {
            HStack(spacing: 10) {
                Text("File and location").accessibilityAddTraits(.isHeader)
                if !showingResult, let safety = actions.uniformSafety { EbbBadge(text: safety) }
                if resultScope.outcome != nil {
                    Spacer(minLength: 4)
                    Button("All results") { resultScope = .all }
                        .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).fixedSize()
                        .accessibilityIdentifier("review.results.all")
                } else if let resultRows, !resultRows.attentionIndices.isEmpty, resultRows.attentionIndices.count < resultRows.indices.count {
                    Spacer(minLength: 4)
                    PlanReviewAttentionToggle(count: resultRows.attentionIndices.count, isOn: Binding(
                        get: { resultScope == .attention }, set: { resultScope = $0 ? .attention : .all }))
                        .fixedSize()
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(showingResult ? "Outcome" : "Action").frame(width: PlanReviewColumns.actionWidth, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Text("Size").frame(width: PlanReviewColumns.sizeWidth, alignment: .trailing).accessibilityAddTraits(.isHeader)
        }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 24)
            .frame(height: 32)
            .overlay(alignment: .bottom) { WorkspaceDivider() }
    }

    private func confirmButton(filter: PlanReviewFilter?) -> some View {
        Button(approveOnly ? "Approve for client" : actions.actionTitle,
               role: actions.needsCaution ? .destructive : nil) { Task { await run() } }
            .buttonStyle(EbbButtonStyle(tone: .primary))
            .disabled(!canConfirm(filter: filter))
    }

    private func observeExpiration() async {
        guard let expiration else { return }
        while !Task.isCancelled {
            let remaining = expiration.timeIntervalSinceNow
            deadlineReached = remaining <= 0
            guard !deadlineReached else { return }
            let nanoseconds = (min(remaining, 86_400) * 1_000_000_000).rounded(.up)
            do { try await Task.sleep(nanoseconds: UInt64(nanoseconds)) }
            catch { return }
        }
    }

    private func run() async {
        guard canConfirm(filter: currentItemFilter) else { return }
        let client = store.client
        running = true
        error = nil
        defer { running = false }
        do {
            let outcome = try await store.execute(plan, approveOnly: approveOnly) { outcome, owner in
                showResult(outcome, from: owner)
            }
            if !finished {
                if let outcome { showResult(outcome, from: client) }
                else { finished = true }
            }
        } catch PlanReviewError.location(let issue) {
            // Location checks can start between the click and store admission.
            if !issue.isChecking { confirmed = false }
        } catch EbbClientError.http(_, let message, let code) where code == "app-inspection-changed" || code == "app-inspection-expired" {
            confirmed = false
            appReviewRejection = message
            await store.refreshReviews()
        } catch EbbClientError.http(_, let message, let code) {
            if let issue = DuplicateReviewIssue(rawValue: code ?? "") {
                duplicateReviewIssue = issue
                invalidReview = true
                confirmed = false
            } else {
                error = message
                if code == "review-item-unavailable" { confirmed = false }
                sourceChanged = code == "scan-location-changed" || code == "scan-location-protected"
                invalidReview = ["no-plan", "plan-expired", "plan-finished", "plan-running"].contains(code ?? "")
            }
            await store.refreshReviews()
        } catch { self.error = error.localizedDescription }
    }

    private func showResult(_ outcome: PlanExecutionOutcome, from client: EbbClient?) {
        let rows = PlanReviewResults(result: outcome.result, items: plan.items)
        resultRows = rows
        resultScope = rows.initialScope
        itemQuery = ""
        backgroundFilter = nil
        execution = outcome
        resultClient = client
        finished = true
        running = false
    }

    private var closes: Bool { finished || invalidReview || reviewExpired || appReviewRejection != nil || finderRemoval != nil }
    private var canDiscard: Bool { !invalidReview && store.supportsReviewLifecycle }

    private func cancel() {
        if closes || !canDiscard { dismiss() } else { Task { await discard() } }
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
