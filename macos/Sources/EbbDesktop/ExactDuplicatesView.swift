import EbbCore
import SwiftUI

struct ExactDuplicatesView: View {
    @ObservedObject var store: EbbStore
    @AppStorage("duplicates.minimum") private var minimum = 10
    @AppStorage("duplicates.comparison") private var comparison = true
    @ObservedObject private var choices: DuplicateChoices
    @ObservedObject private var live: LiveScanState
    @ObservedObject private var projection: DuplicateResultProjectionCache
    @State private var showingSearchError = false
    @FocusState private var focusedView: Bool?

    init(store: EbbStore) {
        self.store = store
        choices = store.duplicateChoices
        live = store.liveScan
        projection = store.duplicateChoices.resultProjection
    }
    private func projectionRequest(_ result: DuplicateResult) -> DuplicateProjectionRequest {
        .init(result: result, filter: result.referencePath == nil ? choices.resultFilter : nil)
    }
    var body: some View {
        let display = store.displayedDuplicates
        let result = display?.result
        let search = store.duplicateSearchActions(minimum: minimum)
        let discoveryProblems = choices.independentFolder == nil ? 0 : store.folderDuplicateSearch.phase.displayed?.inventory.problems ?? 0
        let outcome = DuplicateSearchOutcome(result: result, running: display?.running == true, error: display?.error, stopped: display?.stopped ?? false, discoveryProblems: discoveryProblems)
        let groups = result?.groups ?? []
        let request = result.map(projectionRequest)
        let presentation = projection.display(request, keeping: choices.kept)
        let current = presentation.projection
        let visible = current.groups
        let draft = choices.reviewDraft
        let resultRevision = draft.revision
        let scope = DuplicateReviewScope(current, skipping: draft.skippedGroups, keeping: draft.keepers, leaving: draft.leftCopies)
        let locationCheck = current.locationCheckGroupIDs.first { !draft.skippedGroups.contains($0) }
        let changedCount = choices.changedMatches.isEmpty ? 0 : visible.lazy.filter { choices.changedMatches.contains($0.id) }.count
        let previewChanged = !choices.previewChangedMatches.isEmpty && visible.contains { choices.previewChangedMatches.contains($0.id) }
        let resultFiltered = result?.referencePath == nil && choices.resultFilter.isActive
        let locationIssue = store.duplicateFolderLocationIssue ?? store.duplicateSavedLocationIssue
        let reveal: ((String) -> Void)? = locationIssue == nil ? { store.revealDuplicatePath($0) } : nil
        let review = DuplicateReviewReadiness(checking: store.loading || store.duplicateRunning,
            supported: choices.independentFolder == nil ? store.supportsVerifiedDuplicateRemoval : store.supportsFolderDuplicateRemoval, result: result, staleResultTime: store.staleDuplicateResultTime,
            independentOwnerAvailable: choices.independentFolder == nil ? nil : store.folderDuplicateSearch.phase.ready != nil,
            locationUnavailable: locationIssue != nil)
        let earlierFolderMatches = choices.independentFolder != nil && store.folderDuplicateSearch.phase.ready == nil
        let canChangeReviewScope = !presentation.updating && !store.working && !earlierFolderMatches && locationIssue == nil
        VStack(spacing: 0) {
            DuplicateSearchControls(store: store, choices: choices, minimum: $minimum, search: search)
            HStack(spacing: 14) {
                HStack(spacing: 2) {
                    ForEach([(true, "Compare"), (false, "Groups")], id: \.0) { value, label in
                        Button {
                            if comparison && !value {
                                let ready = ownsProjection(presentation.reviewRequest) ? visible : []
                                choices.handoffToGroups(ready, filterHits: current.filterHits, revision: resultRevision)
                            } else if !comparison && value, ownsProjection(presentation.reviewRequest),
                                      let group = visible.first(where: { $0.id == choices.selectedGroupID }) {
                                choices.requestComparisonReveal(in: group, revision: resultRevision, filterHit: current.filterHits[group.id])
                            }
                            comparison = value
                        } label: {
                            Text(label)
                                .font(.system(size: 13, weight: .medium))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .foregroundStyle(comparison == value ? EbbTheme.tide : EbbTheme.muted)
                        }
                        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, selected: comparison == value, tint: EbbTheme.tide, selectedFillOpacity: 0.14, hoverFill: EbbTheme.tide.opacity(0.06), pressedFill: EbbTheme.tide.opacity(0.18), showsBorder: true, focused: focusedView == value))
                        .focused($focusedView, equals: value)
                        .accessibilityLabel(label)
                        .accessibilityAddTraits(comparison == value ? [.isSelected] : [])
                    }
                }
                .padding(2)
                .frame(width: 176, height: 28)
                .background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Results view")
                if let locationIssue {
                    locationStatus(locationIssue)
                } else if store.folderDuplicateSearch.isBusy {
                    FolderDuplicateProgressView(phase: store.folderDuplicateSearch.phase).frame(width: 300, alignment: .leading)
                } else if store.busyAction == "Starting duplicate search…" {
                    ProgressView().controlSize(.small)
                    Text("Starting search…").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                } else if store.duplicateRunning {
                    DuplicateSearchProgress(state: store.liveOperations).frame(width: 240, alignment: .leading)
                } else if let message = display?.error, !message.isEmpty {
                    Label("Search needs attention", systemImage: "exclamationmark.circle")
                        .font(.system(size: 12)).foregroundStyle(EbbTheme.orange).lineLimit(1)
                    Button("Details") { showingSearchError = true }.buttonStyle(.borderless)
                        .help(message)
                        .popover(isPresented: $showingSearchError) {
                            WorkspaceScrollView {
                                Text(message).font(.system(size: 14)).textSelection(.enabled).padding(18)
                            }.frame(width: 390, height: 210)
                        }
                } else if display?.stopped == true {
                    Text("Search stopped").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).fixedSize()
                }
                if let result, locationIssue != nil {
                    let record = DuplicateSearchRecord(result, headline: choices.independentFolderDisconnected ? "Earlier matches" : "Saved matches")
                    Text(record.headline)
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                        .accessibilityLabel(record.title).help(record.detail)
                } else if let result {
                    let record = DuplicateSearchRecord(result,
                        headline: earlierFolderMatches && !store.folderDuplicateSearch.isBusy ? "Earlier matches" : "Last search")
                    HStack(spacing: 5) {
                        Text(record.headline + " ·").fixedSize()
                        Text(record.location).lineLimit(1).truncationMode(.middle)
                        if let minimum = record.minimum { Text("· " + minimum).fixedSize() }
                        Text("· " + record.completed).lineLimit(1)
                    }.font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                        .accessibilityElement(children: .ignore).accessibilityLabel(record.title)
                        .help(record.detail)
                    if search.optionsDiffer, let repeatLast = search.repeatLast {
                        Button("Repeat last search") { Task { await store.runDuplicateSearch(repeatLast) } }
                            .buttonStyle(.borderless).font(.system(size: 12, weight: .medium))
                            .foregroundStyle(EbbTheme.tide).fixedSize()
                            .disabled(store.working || choices.choosingFolder)
                            .help(record.detail)
                    }
                    if result.skipped > 0 {
                        Text("\(result.skipped.formatted()) unchecked").font(.system(size: 12)).foregroundStyle(EbbTheme.orange).fixedSize()
                            .help("These files could not be read or changed during the search. Shown matches were still verified by content.")
                    }
                    if discoveryProblems > 0 {
                        Text("\(discoveryProblems.formatted()) read issues").font(.system(size: 12)).foregroundStyle(EbbTheme.orange).fixedSize()
                            .help("Some locations could not be read while finding files. Results cover only files that were checked.")
                    }
                } else if !store.supportsFolderDuplicates, store.status?.last == nil, display?.running != true {
                    Text("Scan a disk first, or reconnect to an updated ebb to choose a folder.").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }.frame(height: 30).padding(.horizontal, 24).padding(.bottom, 12)
            if locationIssue == nil, store.duplicateNeedsSubfolder {
                EmptyState(title: "Choose a folder on this disk",
                           message: "To check the entire disk, scan it first and then choose Use disk scan here.",
                           symbol: "externaldrive") {
                    HStack(spacing: 10) {
                        Button("Choose folder…") { Task { await store.chooseDuplicateFolder() } }
                            .buttonStyle(EbbButtonStyle(tone: .primary))
                        Button("Choose disk to scan…") { store.showStoragePicker = true }
                            .buttonStyle(EbbButtonStyle(tone: .secondary))
                    }
                    .disabled(store.working || choices.choosingFolder || store.client == nil)
                }
            } else if groups.isEmpty {
                EmptyState(title: outcome.title, message: outcome.message, symbol: "doc.on.doc") { EmptyView() }
            } else if comparison, let request {
                let result = request.result
                DuplicateComparisonWorkspace(result: result, matches: visible, choices: choices, reveal: reveal,
                    canReview: !presentation.updating && !store.working && review.canReview,
                    canChangeReviewScope: canChangeReviewScope,
                    updatingMatches: presentation.updating, filterHits: current.filterHits,
                    scanDetails: store.scanDetailsPresentation, supportsCopyReview: store.supportsDuplicateCopySelection) { group in
                        requestReview(presentation.reviewRequest, groups: [group.id], draft: draft)
                    }
                    // Keep the copies viewport alive when the matches sidebar
                    // enters or leaves. Native sizing already fits its columns
                    // to the available width; a new result does not need new views.
                    .padding(.horizontal, 24).padding(.bottom, 14)
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 14) {
                        if result?.referencePath == nil { DuplicateResultControls(choices: choices, horizontal: true) }
                        else { Spacer(minLength: 0) }
                        Button("Compare selected match") {
                            if openComparison(presentation.reviewRequest),
                               let group = visible.first(where: { $0.id == choices.selectedGroupID }) {
                                choices.requestComparisonReveal(in: group, revision: resultRevision, filterHit: current.filterHits[group.id])
                            }
                        }
                            .buttonStyle(EbbButtonStyle(tone: .secondary))
                            .disabled(presentation.updating || !visible.contains { $0.id == choices.selectedGroupID })
                            .help("Open the selected group and its copies in Compare. Press Return from a group or copy row.")
                    }.padding(18)
                    WorkspaceDivider()
                    if visible.isEmpty {
                        Text(presentation.updating ? "Updating matches…" : "No matches in this view. Try another type, name or location.")
                            .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        DuplicateFilesOutline(groups: visible, choices: choices, reveal: reveal,
                            startsCollapsed: request?.usesBackgroundFiltering == true, root: result?.root,
                            openComparison: { openComparison(presentation.reviewRequest) }, filterHits: current.filterHits,
                            supportsCopyReview: store.supportsDuplicateCopySelection,
                            canChangeCopyReview: canChangeReviewScope, canChangeKeeper: canChangeReviewScope)
                    }
                }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                .modifier(StorageWorkspacePanel())
                    .padding(.horizontal, 24).padding(.bottom, 14)
            }
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    let matches = resultFiltered ? "\(visible.count.formatted()) of \(groups.count.formatted()) matches" :
                        "\(groups.count.formatted()) \(groups.count == 1 ? "match" : "matches")"
                    let scopeCount = scope.skippedCount == 0 ? matches :
                        "\(scope.includedCount.formatted()) of \(visible.count.formatted()) included"
                    let extra = scope.extraCopyCount == 1 ? "extra copy" : "extra copies"
                    let summary = "\(scopeCount) · \(scope.extraCopyCount.formatted()) \(extra)"
                    Text(presentation.updating ? "Updating matches…" : summary)
                        .font(EbbTheme.caption.weight(.semibold)).monospacedDigit().lineLimit(1)
                    let note = presentation.updating ? "Review is available when the matches are ready." :
                        locationIssue?.recoveryAdvice ??
                            scopeNote(scope, needsLocationCheck: locationCheck != nil, changedCount: changedCount, previewChanged: previewChanged,
                                      filtered: resultFiltered, readiness: review)
                    Text(note)
                        .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1).help(note)
                }.frame(maxWidth: .infinity, alignment: .leading)
                if !comparison, !visible.isEmpty {
                    DuplicateReviewToggle(choices: choices, group: visible.first { $0.id == choices.selectedGroupID },
                        enabled: canChangeReviewScope)
                }
                if review.offersReconnect { Button("Reconnect") { Task { await store.reconnect() } }.disabled(store.working) }
                if result != nil && !presentation.updating {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(DiskFormat.bytes(scope.extraBytes)).font(EbbTheme.heading).monospacedDigit()
                        Text("Estimated extra size").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                    }.fixedSize(horizontal: true, vertical: false)
                        .accessibilityElement(children: .combine)
                        .help("Estimated recoverable space for the extra copies. Files in Trash still use space.")
                }
                if let locationCheck, !presentation.updating {
                    if !comparison || choices.visibleMatchIndex(in: visible).map({ visible[$0].id }) != locationCheck {
                        Button("Check file locations") {
                            if openComparison(presentation.reviewRequest) { choices.selectedGroupID = locationCheck }
                        }.buttonStyle(EbbButtonStyle(tone: .secondary)).fixedSize()
                    }
                } else {
                    Button(reviewTitle(count: scope.includedCount, filtered: resultFiltered, skipped: scope.skippedCount > 0,
                                       updating: presentation.updating)) {
                        if let committed = presentation.reviewRequest {
                            requestReview(committed, groups: scope.includedGroupIDs(), draft: draft)
                        }
                    }.buttonStyle(EbbButtonStyle(tone: .primary)).fixedSize()
                        .disabled(presentation.updating || !scope.hasExtras || store.working || !review.canReview)
                        .help("Review the selected extra copies in the included matches.")
                }
            }.padding(.horizontal, 24).frame(height: 60).background(EbbTheme.panel)
                .overlay(alignment: .top) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
        }.task(id: request) {
            if let request, request.usesBackgroundFiltering {
                await projection.load(request, keeping: choices.kept)
            }
        }
    }

    @ViewBuilder private func locationStatus(_ issue: SavedLocationIssue) -> some View {
        if issue.isChecking {
            ProgressView().controlSize(.small).accessibilityHidden(true)
            Text(issue.title).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .lineLimit(1).help(issue.root)
        } else {
            Label(issue.title, systemImage: "externaldrive.badge.exclamationmark")
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.warning).lineLimit(1)
                .help(issue.recoveryAdvice ?? issue.root)
            if case .searchFolderUnmounted = issue {
                Button("Choose folder…") { Task { await store.chooseDuplicateFolder() } }
                    .fixedSize().disabled(store.working || choices.choosingFolder || store.client == nil)
            } else if issue.canRecheck {
                SavedLocationRetryButton(live: live, recheck: store.recheckSavedLocation).fixedSize()
            } else {
                Button("Choose location…") { store.showStoragePicker = true }.fixedSize()
            }
        }
    }

    private func scopeNote(_ scope: DuplicateReviewScope, needsLocationCheck: Bool, changedCount: Int, previewChanged: Bool, filtered: Bool,
                           readiness: DuplicateReviewReadiness) -> String {
        if needsLocationCheck { return "An included match has paths that look identical." }
        guard readiness.canReview else { return readiness.message }
        if previewChanged { return "Search again to review matches with changed copies." }
        if changedCount == 1 { return "1 changed match stays out of review." }
        if changedCount > 1 { return "\(changedCount.formatted()) changed matches stay out of review." }
        if scope.leftCopyCount > 0 {
            let count = scope.leftCopyCount.formatted()
            let extras = scope.leftCopyCount == 1 ? "extra copy stays" : "extra copies stay"
            return "\(count) \(extras) in place by choice."
        }
        if scope.skippedCount > 0 {
            if filtered && scope.hasExtras {
                let matches = scope.skippedCount == 1 ? "match" : "matches"
                return "\(scope.skippedCount.formatted()) \(matches) skipped · Every extra copy in included matches"
            }
            let matches = scope.skippedCount == 1 ? "match will" : "matches will"
            return "\(scope.skippedCount.formatted()) \(matches) stay in place."
        }
        return filtered && scope.hasExtras ? "Includes every extra copy in each visible match." : readiness.message
    }

    private func reviewTitle(count: Int, filtered: Bool, skipped: Bool, updating: Bool) -> String {
        guard count > 0, !updating else { return "Review matches" }
        let match = count == 1 ? "match" : "matches"
        if skipped { return "Review \(count.formatted()) included \(match)" }
        return filtered ? "Review \(count.formatted()) visible \(match)" : "Review \(count.formatted()) \(match)"
    }

    private func requestReview(_ request: DuplicateProjectionRequest?, groups: Set<String>, draft: DuplicateReviewDraft) {
        guard let request, !groups.isEmpty, ownsProjection(request) else { return }
        Task { await store.reviewDuplicateMatches(request.result, groups: groups, draft: draft) }
    }

    private func openComparison(_ request: DuplicateProjectionRequest?) -> Bool {
        guard ownsProjection(request) else { return false }
        comparison = true
        return true
    }

    private func ownsProjection(_ request: DuplicateProjectionRequest?) -> Bool {
        guard let request, let shown = store.displayedDuplicates?.result else { return false }
        return projectionRequest(shown) == request && projection.isCurrent(request)
    }
}
