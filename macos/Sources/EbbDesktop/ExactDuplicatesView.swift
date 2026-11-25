import EbbCore
import SwiftUI

struct ExactDuplicatesView: View {
    @ObservedObject var store: EbbStore
    @AppStorage("duplicates.minimum") private var minimum = 10
    @AppStorage("duplicates.comparison") private var comparison = true
    @ObservedObject private var choices: DuplicateChoices
    @StateObject private var projection = DuplicateResultProjectionCache()
    @State private var showingSearchError = false
    @FocusState private var focusedView: Bool?

    init(store: EbbStore) { self.store = store; choices = store.duplicateChoices }
    private func visibleGroups(in result: DuplicateResult?) -> [DuplicateGroup] {
        guard let result else { projection.clear(); return [] }
        if result.referencePath != nil { return result.groups }
        return projection.groups(in: result, filter: choices.resultFilter, keeping: choices.kept)
    }
    private func hasExtras(in groups: [DuplicateGroup]) -> Bool {
        groups.contains { group in
            let keeper = group.copyToKeep(preferred: choices.kept[group.id])?.path
            return group.copies.contains { $0.path != keeper }
        }
    }
    private func optionsChanged(since result: DuplicateResult) -> Bool {
        let size = UInt64([1, 10, 100].contains(minimum) ? minimum : 10) * 1_000_000
        let path = store.duplicateSearchPath
        let reference = choices.reference(for: store.duplicateContextRoot)
        return path != result.root || reference != result.referencePath || reference == nil && result.minSize != max(size, 1 << 20)
    }

    var body: some View {
        let display = store.displayedDuplicates
        let result = display?.result
        let discoveryProblems = choices.independentFolder == nil ? 0 : store.folderDuplicateSearch.phase.displayed?.inventory.problems ?? 0
        let outcome = DuplicateSearchOutcome(result: result, running: display?.running == true, error: display?.error, stopped: display?.stopped ?? false, discoveryProblems: discoveryProblems)
        let groups = result?.groups ?? []
        let visible = visibleGroups(in: result)
        let resultFiltered = result?.referencePath == nil && choices.resultFilter.isActive
        let extraBytes = visible.reduce(0) { $0 + $1.extraBytes(keeping: choices.kept[$1.id]) }
        let review = DuplicateReviewReadiness(checking: store.loading || store.duplicateRunning,
            supported: choices.independentFolder == nil ? store.supportsVerifiedDuplicateRemoval : store.supportsFolderDuplicateRemoval, result: result, staleResultTime: store.staleDuplicateResultTime,
            independentOwnerAvailable: choices.independentFolder == nil ? nil : store.folderDuplicateSearch.phase.ready != nil)
        VStack(spacing: 0) {
            DuplicateSearchControls(store: store, choices: choices, minimum: $minimum)
            HStack(spacing: 14) {
                HStack(spacing: 2) {
                    ForEach([(true, "Compare"), (false, "Groups")], id: \.0) { value, label in
                        Button {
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
                if store.folderDuplicateSearch.isBusy {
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
                if let result {
                    let record = DuplicateSearchRecord(result)
                    Text(record.title)
                        .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle)
                        .help(record.detail)
                    if result.skipped > 0 {
                        Text("\(result.skipped.formatted()) unchecked").font(.system(size: 12)).foregroundStyle(EbbTheme.orange).fixedSize()
                            .help("These files could not be read or changed during the search. Shown matches were still verified by content.")
                    }
                    if discoveryProblems > 0 {
                        Text("\(discoveryProblems.formatted()) read issues").font(.system(size: 12)).foregroundStyle(EbbTheme.orange).fixedSize()
                            .help("Some locations could not be read while finding files. Results cover only files that were checked.")
                    }
                    if optionsChanged(since: result) {
                        Text("New options apply on search").font(.system(size: 12)).foregroundStyle(EbbTheme.orange).fixedSize()
                    }
                } else if !store.supportsFolderDuplicates, store.status?.last == nil, display?.running != true {
                    Text("Scan a disk first, or reconnect to an updated ebb to choose a folder.").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }.frame(height: 30).padding(.horizontal, 24).padding(.bottom, 12)
            if groups.isEmpty {
                EmptyState(title: outcome.title, message: outcome.message, symbol: "doc.on.doc") { EmptyView() }
            } else if comparison, let result {
                DuplicateComparisonWorkspace(result: result, matches: visible, choices: choices, reveal: store.reveal,
                    canReview: !store.working && review.canReview) { group in
                        requestReview(result, groups: [group.id])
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
                        Button("Compare selected match") { comparison = true }
                            .buttonStyle(EbbButtonStyle(tone: .secondary))
                            .disabled(!visible.contains { $0.id == choices.selectedGroupID })
                            .help("Open the selected group and its copies in Compare. Press Return from a group or copy row.")
                    }.padding(18)
                    WorkspaceDivider()
                    if visible.isEmpty {
                        Text("No matches in this view. Try another type, name or location.")
                            .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        DuplicateFilesOutline(groups: visible, choices: choices, reveal: store.reveal, root: result?.root,
                            openComparison: { comparison = true })
                    }
                }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                .modifier(StorageWorkspacePanel())
                    .padding(.horizontal, 24).padding(.bottom, 14)
            }
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text((resultFiltered ? "\(visible.count.formatted()) of \(groups.count.formatted()) matches" : "\(groups.count.formatted()) \(groups.count == 1 ? "match" : "matches")") + " · \(DiskFormat.bytes(extraBytes)) estimated in extra copies").font(.system(size: 13, weight: .semibold))
                    Text(review.message).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if review.offersReconnect { Button("Reconnect") { Task { await store.reconnect() } }.disabled(store.working) }
                Button(resultFiltered ? "Review filtered matches" : "Review extra copies") {
                    if let result {
                        requestReview(result, groups: Set(visible.map(\.id)))
                    }
                }.buttonStyle(EbbButtonStyle(tone: .primary)).disabled(!hasExtras(in: visible) || store.working || !review.canReview)
                    .help(resultFiltered ? "Review extra copies only in the filtered matches. Hidden matches stay untouched." : "Review extra copies in all matches")
            }.padding(.horizontal, 24).padding(.vertical, 12).background(EbbTheme.panel)
                .overlay(alignment: .top) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
        }
    }

    private func requestReview(_ result: DuplicateResult, groups: Set<String>) {
        let keepers = choices.kept
        Task { await store.reviewDuplicateMatches(result, groups: groups, keeping: keepers) }
    }
}
