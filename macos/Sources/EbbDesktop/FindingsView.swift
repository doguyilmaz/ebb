import AppKit
import EbbCore
import SwiftUI

struct FindingsView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: FindingsState
    @StateObject private var loadingGate = DelayedLoadingGate()
    @State private var savedLocationIssue: SavedLocationIssue?
    @State private var checkingSavedLocation: Bool
    @State private var showsSelectionOptions = false
    @StateObject private var selectionInput = WindowKeyboardInput.State()

    init(store: EbbStore) {
        self.store = store
        state = store.findingsState
        _savedLocationIssue = State(initialValue: store.currentSavedLocationIssue)
        _checkingSavedLocation = State(initialValue: store.liveScan.checkingSavedLocation)
    }

    private var sourceIssue: SavedLocationIssue? {
        guard let savedLocationIssue, savedLocationIssue.root == store.status?.last?.root else { return nil }
        return savedLocationIssue
    }

    var body: some View {
        let all = state.showIgnored ? state.all : store.findings
        let selected = state.selectedItems(store.findings, ids: store.selectedFindings)
        let scope = store.cleanupReviewScope
        let pathRequest = scope.locationQuery.map { CleanupPathSearchRequest(readID: state.read.id, query: $0, findings: all) }
        let matches = pathRequest.flatMap(state.locationMatches)
        let findingLocations = pathRequest != nil && matches == nil
        let summary = state.showsSelection ? selected : state.visible(all, category: store.findingCategory,
                                                                       locationMatches: pathRequest == nil ? nil : matches ?? [])
        let listed = state.matchingOutcome(summary)
        let visibleIDs: Set<String>? = findingLocations ? nil : (selected.isEmpty ? [] : Set(listed.lazy.map(\.id)))
        let groups = CleanupGroup.grouped(listed)
        let inspected = inspection(groups: groups, findings: listed)
        let client = store.client
        let availability = checkingSavedLocation && sourceIssue == nil ? .checkingLocation : CleanupReviewAvailability(store: store)
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                EbbPageHeading(title: "Clean up", subtitle: subtitle(hasRows: !all.isEmpty))
                Group {
                    if let preparation = store.currentCleanupReviewPreparation {
                        CleanupReviewProgress(preparation: preparation) {
                            store.cancelCleanupReviewPreparation(preparation.draft.id)
                        }
                    } else {
                        VStack(alignment: .trailing, spacing: 4) {
                            if state.showsSelection {
                                Text(selected.count.formatted()).font(EbbTheme.number)
                                Text("Selected").font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                            } else if pathRequest != nil {
                                Text(findingLocations ? "—" : listed.count.formatted()).font(EbbTheme.number)
                                Text("Matching items").font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                            } else {
                                Text(listed.isEmpty && (!store.cleanupFindingsAreCurrent || state.read.error != nil) ? "—" :
                                    DiskFormat.bytes(groups.reduce(UInt64.zero) { $0.addingBytes($1.bytes) })).font(EbbTheme.number)
                                Text("Size in this view").font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                            }
                        }.fixedSize().accessibilityElement(children: .combine)
                    }
                }.frame(width: 298, alignment: .trailing)
            }.frame(height: 56).padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 14)
            HStack(spacing: 16) {
                if state.showsSelection {
                    Label("Checked items", systemImage: "checkmark.square")
                        .font(EbbTheme.heading).foregroundStyle(EbbTheme.tide).accessibilityAddTraits(.isHeader)
                    Text("All filters").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    Spacer(minLength: 0)
                } else {
                    filters(all: all, listed: listed, scope: scope, findingLocations: findingLocations)
                }
            }.frame(height: 32).padding(.horizontal, 24).padding(.bottom, 18)
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    listHeading(itemCount: listed.count, categoryCount: groups.count, scope: scope, findingLocations: findingLocations)
                    ZStack {
                        CleanupOutline(groups: groups, highlightedKey: inspected?.key, scope: scope, selection: $store.selectedFindings, expanded: $state.expandedGroups,
                            canChangeSelection: {
                                !findingLocations && scope == store.cleanupReviewScope && store.client === client &&
                                    store.canReviewCleanupFindings && !store.working && !store.loading
                            },
                            inspect: { key in
                                if let pathRequest {
                                    guard scope == store.cleanupReviewScope else { return }
                                    state.openLocationMatch(key, request: pathRequest)
                                } else {
                                    state.inspect(key)
                                }
                            }, showLocations: { state.inspectorPage = .locations }, sourceUnavailable: sourceIssue != nil)
                        if listed.isEmpty && !summary.isEmpty {
                            Text("No items with this action").foregroundStyle(EbbTheme.secondary).allowsHitTesting(false)
                        }
                    }
                    WorkspaceDivider()
                    CleanupSelectionFooter(store: store, selected: selected, scope: scope, visibleIDs: visibleIDs,
                        showsSelection: state.showsSelection, availability: availability, hasRecordedSuggestions: !all.isEmpty,
                        toggleSelectionView: { state.showsSelection.toggle() })
                }.frame(width: 420)
                WorkspaceDivider(axis: .vertical)
                if let inspected {
                    let showSummary = { state.inspect(nil) }
                    switch inspected.content {
                    case .finding(let finding):
                        FindingInspectorView(store: store, finding: finding, page: $state.inspectorPage,
                            locationsState: state.locations, scope: scope, sourceUnavailable: sourceIssue != nil,
                            inspectionKey: inspected.key, showSummary: showSummary).id(finding.id)
                    case .category(let group):
                        if group.category != "stale-project", group.findings.count == 1, let finding = group.findings.first {
                            FindingInspectorView(store: store, finding: finding, page: $state.inspectorPage,
                                locationsState: state.locations, scope: scope, sourceUnavailable: sourceIssue != nil,
                                inspectionKey: inspected.key, showSummary: showSummary).id(finding.id)
                        } else {
                            CleanupCategoryInspector(store: store, group: group, scope: scope, showSummary: showSummary) { key in
                                state.expandedGroups.insert(group.category); state.inspect(key)
                            }
                        }
                    }
                } else if !summary.isEmpty {
                    let showsChecked = state.showsSelection || (!selected.isEmpty && availability == .available)
                    CleanupFindingsSummary(findings: showsChecked ? selected : summary, showsSelection: showsChecked, visibleIDs: showsChecked ? visibleIDs : nil,
                        showSelected: state.showsSelection ? nil : { state.showsSelection = true }, availability: availability,
                        selectedOutcome: scope.outcome) { outcome in
                        guard scope == store.cleanupReviewScope else { return }
                        state.outcome = scope.outcome == outcome ? nil : outcome
                        state.inspect(nil)
                    }
                } else if findingLocations {
                    EmptyState(title: "Finding matching locations…", message: "Looking in the paths recorded by this scan.", symbol: "magnifyingglass") { EmptyView() }
                } else {
                    emptyPanel(hasItems: !all.isEmpty)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .modifier(StorageWorkspacePanel())
                .padding(.horizontal, StorageWorkspaceLayout.inset)
                .padding(.bottom, StorageWorkspaceLayout.bottomInset)
        }.onChange(of: state.showIgnored) { _ in Task { await store.load(force: true) } }
            .onReceive(store.liveScan.$savedLocationIssue) { savedLocationIssue = $0 }
            .onReceive(store.liveScan.$checkingSavedLocation.removeDuplicates()) { checkingSavedLocation = $0 }
            .task(id: pathRequest) { await state.searchLocations(pathRequest) }
            .onAppear { loadingGate.update(loading: store.loading) }
            .onChange(of: store.loading) { loadingGate.update(loading: $0) }
    }

    private func listHeading(itemCount: Int, categoryCount: Int, scope: CleanupReviewScope, findingLocations: Bool) -> some View {
        let items = "\(itemCount.formatted()) \(itemCount == 1 ? "suggestion" : "suggestions")"
        return HStack(spacing: 8) {
            if let outcome = state.outcome {
                Label(outcome.title, systemImage: outcome.symbol)
                    .foregroundStyle(outcome.tint).lineLimit(1)
                Button("All actions") { state.outcome = nil }
                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).fixedSize()
                    .accessibilityLabel("Clear action filter")
            } else if findingLocations {
                Text("Looking up locations…")
            } else if scope.locationQuery != nil {
                Text("\(items) with matching paths")
            } else if !state.showsSelection {
                Text("\(categoryCount.formatted()) \(categoryCount == 1 ? "category" : "categories") · " + items)
            } else {
                Text(items)
            }
            Spacer(minLength: 0)
            if state.outcome != nil {
                Text(items).fixedSize()
            } else if state.showIgnored && !state.showsSelection {
                Text("Includes ignored")
            }
            Text(state.showsSelection ? "Review size" : "Size").fontWeight(.medium).fixedSize()
        }.font(.system(size: 12)).foregroundStyle(EbbTheme.muted).frame(height: 38)
            .padding(.leading, 18).padding(.trailing, 38)
    }

    @ViewBuilder private func filters(all: [FindingView], listed: [FindingView], scope: CleanupReviewScope,
                                      findingLocations: Bool) -> some View {
        let client = store.client
        NativeSafetyPicker(selection: $state.safety).frame(minWidth: 360, maxWidth: 520).frame(height: 24)
        Spacer(minLength: 0)
        EbbSearchField(prompt: "Find item or path", text: $state.filter).frame(width: 220)
            .help("Search item names or enter a path such as Caches/Archive.")
        Menu {
            Button("All kinds") { store.findingCategory = nil }
            ForEach(Array(Set(all.map(\.category))).sorted(), id: \.self) { category in
                Button(EbbCategory.title(category)) { store.findingCategory = category }
            }
        } label: {
            Text(store.findingCategory.map(EbbCategory.title) ?? "All kinds").lineLimit(1).truncationMode(.tail).frame(width: 120, alignment: .leading)
        }.menuStyle(.borderlessButton).frame(width: 136)
            .help(store.findingCategory.map(EbbCategory.title) ?? "Filter by cleanup kind")
        Button {
            selectionInput.forwardingWindow = NSApp.keyWindow
            selectionInput.usesKeyboard = NSApp.currentEvent?.type == .keyDown || NSApp.currentEvent?.type == .keyUp
            showsSelectionOptions.toggle()
        } label: { Label("Select…", systemImage: "checklist") }
            .buttonStyle(EbbButtonStyle(tone: .quiet)).fixedSize().frame(width: 80, alignment: .trailing)
            .help("Check cleanup items together and see what each choice includes.")
            .accessibilityIdentifier("cleanup.selection.open")
            .onChange(of: showsSelectionOptions) { if !$0 { selectionInput.forwardingWindow = nil } }
            .popover(isPresented: $showsSelectionOptions, arrowEdge: .bottom) {
                let checked = store.selectedFindings
                let visit = store.workspaceVisit
                let choices = CleanupSelectionChoices(shown: listed, findings: store.findings, checked: checked,
                                                      isFindingLocations: findingLocations)
                CleanupSelectionPanel(choices: choices, availability: CleanupReviewAvailability(store: store),
                                      showsIgnored: $state.showIgnored, input: selectionInput, matchesPaths: scope.locationQuery != nil) { choice in
                    guard showsSelectionOptions, store.section == .findings, store.workspaceVisit == visit,
                          store.client === client, store.selectedFindings == checked else { return }
                    switch choice {
                    case .add(let preset):
                        guard store.cleanupReviewScope == scope, CleanupReviewAvailability(store: store) == .available,
                              let additions = choices[preset].additions, !additions.isEmpty else { return }
                        store.selectedFindings.formUnion(additions)
                    case .uncheckOutside:
                        guard store.cleanupReviewScope == scope, let outside = choices.checkedOutside else { return }
                        store.selectedFindings.subtract(outside)
                    case .clear:
                        store.selectedFindings.removeAll()
                    }
                    showsSelectionOptions = false
                }
                .onChange(of: state.showIgnored) { _ in showsSelectionOptions = false }
            }
    }

    private func subtitle(hasRows: Bool) -> String {
        if let sourceIssue { return sourceIssue.title + ". " + sourceIssue.cleanupRecoveryAdvice }
        if hasRows, state.read.error != nil { return "Couldn’t refresh cleanup items. Showing the previous list." }
        if hasRows, !store.cleanupFindingsAreCurrent { return "Showing the previous list while cleanup items refresh." }
        return "Tick what you want to remove. Your files stay in place until you confirm."
    }

    @ViewBuilder private func emptyPanel(hasItems: Bool) -> some View {
        if store.loading {
            if loadingGate.isVisible {
                EmptyState(title: "Reading cleanup items…", message: "Ebb is loading findings from your scan.", symbol: "doc.text.magnifyingglass") { EmptyView() }
            } else {
                Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else if let error = state.read.error {
            EmptyState(title: "Couldn’t read cleanup items", message: "Try loading the findings from this scan again.", symbol: "exclamationmark.circle") {
                if !hasItems {
                    Button("Try again", action: reload).buttonStyle(EbbButtonStyle(tone: .primary))
                        .disabled(store.client == nil).help(error)
                }
            }
        } else if store.status == nil && !hasItems && store.client == nil {
            EmptyState(title: "Cleanup is unavailable", message: "Connect to the background service to read your scans.", symbol: "externaldrive.badge.exclamationmark") {
                Button("Connect") { Task { await store.connect() } }.buttonStyle(EbbButtonStyle(tone: .primary))
            }
        } else if store.status?.last == nil && !hasItems {
            EmptyState(title: "No scan yet", message: "Scan this Mac or choose a folder to see cleanup items you can review.", symbol: "sparkles") {
                Button(store.scanRunning ? "Scanning…" : "Scan") {
                    Task { await store.scan(full: true) }
                }.buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.working || store.client == nil)
            }
        } else if !store.cleanupFindingsAreCurrent {
            EmptyState(title: "Load cleanup items", message: "Read the findings from your latest scan.", symbol: "doc.text.magnifyingglass") {
                if !hasItems {
                    Button("Load findings", action: reload).buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.client == nil)
                }
            }
        } else if state.showsSelection {
            EmptyState(title: "Nothing selected", message: "Return to your filters to check cleanup items.", symbol: "checkmark.square") { EmptyView() }
        } else if hasItems {
            let searchesLocations = store.cleanupReviewScope.locationQuery != nil
            EmptyState(title: searchesLocations ? "No matching locations" : "No matching cleanup items", message: "Clear the search and filters to see the full list.", symbol: "magnifyingglass") {
                Button("Clear filters") {
                    state.filter = ""
                    state.safety = "all"
                    state.outcome = nil
                    store.findingCategory = nil
                }.buttonStyle(EbbButtonStyle(tone: .primary))
            }
        } else {
            EmptyState(title: "No cleanup items in this scan", message: "You can still browse the files and folders in this scan.", symbol: "checkmark.circle") {
                Button("Browse this scan") { store.section = .explore }.buttonStyle(EbbButtonStyle(tone: .primary))
            }
        }
    }

    private func reload() { Task { await store.load(force: true) } }

    private func inspection(groups: [CleanupGroup], findings: [FindingView]) -> (key: String, content: CleanupOutlineContent)? {
        if let key = state.inspectedKey {
            if !state.showsSelection, state.outcome == nil, store.cleanupReviewScope.locationQuery == nil,
               let group = groups.first(where: { "category:" + $0.category == key }) { return (key, .category(group)) }
            if let finding = findings.first(where: { "finding:" + $0.id == key }) { return (key, .finding(finding)) }
        }
        return nil
    }
}

private struct CleanupReviewProgress: View {
    let preparation: CleanupReviewPreparation
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small).frame(width: 16).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(preparation.title).font(EbbTheme.caption.weight(.semibold))
                if let title = preparation.itemTitle {
                    Text(title).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .lineLimit(1).truncationMode(.middle).help(title)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("Cancel", action: cancel).controlSize(.small).fixedSize()
                .disabled(preparation.isCancelling).accessibilityLabel("Cancel cleanup review")
                .help("Close this request. Your selection stays checked.")
        }
    }
}
