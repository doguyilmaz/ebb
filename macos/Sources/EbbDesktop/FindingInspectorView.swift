import EbbCore
import SwiftUI

struct FindingInspectorView: View {
    @ObservedObject var store: EbbStore
    let finding: FindingView
    @Binding var page: FindingInspectorPage
    let locationsState: FindingLocationsState
    let scope: CleanupReviewScope
    let sourceUnavailable: Bool
    let inspectionKey: String?
    let showSummary: (() -> Void)?
    @State private var ignoring = false
    @State private var showsNote = false

    init(store: EbbStore, finding: FindingView, page: Binding<FindingInspectorPage>, locationsState: FindingLocationsState,
         scope: CleanupReviewScope? = nil, sourceUnavailable: Bool = false, inspectionKey: String? = nil,
         showSummary: (() -> Void)? = nil) {
        self.store = store; self.finding = finding; _page = page
        self.locationsState = locationsState
        self.scope = scope ?? store.cleanupReviewScope
        self.sourceUnavailable = sourceUnavailable
        self.inspectionKey = inspectionKey
        self.showSummary = showSummary
    }
    private var ignored: Bool { finding.ignored }
    private var showsWholeItemScope: Bool { page == .locations || scope.locationQuery != nil }

    private var recordedLocationScope: String {
        let protected = finding.keptLocations
        let available = finding.targets.count - protected
        let count = "\(available.formatted()) for review"
        return protected == 0 ? count : count + " · \(protected.formatted()) protected"
    }

    private var revealLocation: ((String) -> Void)? {
        guard !sourceUnavailable else { return nil }
        return store.revealSavedPath
    }

    var body: some View {
        let client = store.client
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(finding.title).font(EbbTheme.title).lineLimit(2).truncationMode(.middle)
                        .fixedSize(horizontal: false, vertical: true).help(finding.title).accessibilityAddTraits(.isHeader)
                    HStack(spacing: 8) {
                        EbbBadge(text: finding.safety)
                        if ignored { Text("Ignored").font(.system(size: 13)).foregroundStyle(EbbTheme.muted) }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(DiskFormat.bytes(finding.canReview ? finding.reviewBytes : finding.bytes)).font(EbbTheme.number)
                    Text(!finding.canReview ? "Recorded size" : finding.keptLocations > 0 ? "Size for review" : "Estimated size")
                        .font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                }.fixedSize()
            }.frame(height: CleanupWorkspaceMetrics.inspectorHeadingHeight).padding(.horizontal, CleanupWorkspaceMetrics.inspectorInset)
            HStack {
                Picker("Cleanup item details", selection: $page) {
                    Text("Overview").tag(FindingInspectorPage.overview)
                    Text("Locations").tag(FindingInspectorPage.locations)
                    Text("Details").tag(FindingInspectorPage.details)
                }.pickerStyle(.segmented).labelsHidden().fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                if let showSummary {
                    Button(scope.selectedIDs == nil ? "Cleanup summary" : "Selection summary", action: showSummary)
                        .buttonStyle(.borderless)
                }
            }.padding(.horizontal, CleanupWorkspaceMetrics.inspectorInset).frame(height: CleanupWorkspaceMetrics.inspectorNavigationHeight)
            WorkspaceDivider()
            if page == .locations {
                FindingLocationsView(targets: finding.targets, findingID: finding.id, protectedCount: finding.keptLocations,
                    reviewCount: finding.partiallyProtectedReviewCount, state: locationsState,
                    reveal: revealLocation)
            } else {
                WorkspaceScrollView {
                    FindingDetailView(store: store, finding: finding, context: page == .details ? .details : .inspector,
                        showLocations: { openLocations(.all) },
                        showProtectedLocations: { openLocations(.protected) },
                        showReviewLocations: { openLocations(.forReview) }, sourceUnavailable: sourceUnavailable)
                        .padding(CleanupWorkspaceMetrics.inspectorInset)
                        .background(ScrollBottomFadeAnchor(color: EbbTheme.nativePanel,
                            bottomPadding: CleanupWorkspaceMetrics.inspectorInset).frame(width: 0, height: 0))
                }.id(page)
            }
            WorkspaceDivider()
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    if finding.canReview, let inspectionKey {
                        Toggle(showsWholeItemScope ? "Select whole item" : "Add to selection", isOn: Binding(
                            get: { store.selectedFindings.contains(finding.id) },
                            set: { selected in
                                guard let client, !sourceUnavailable, !ignoring else { return }
                                store.setCleanupFinding(finding.id, selected: selected, inspection: inspectionKey, scope: scope, client: client)
                            }))
                            .toggleStyle(.checkbox).font(EbbTheme.caption)
                            .disabled(!store.canReviewCleanupFindings || store.working || store.loading || sourceUnavailable || ignoring)
                            .help(showsWholeItemScope ? "Include the whole item in the selection. Location filters change only the list." : "Include this item in the shared cleanup selection.")
                            .accessibilityIdentifier("cleanup.inspector.selection")
                    }
                    if page == .locations && finding.canReview && !finding.targets.isEmpty && store.client != nil {
                        Text(recordedLocationScope)
                            .font(EbbTheme.caption).monospacedDigit().foregroundStyle(EbbTheme.secondary)
                            .lineLimit(1).minimumScaleFactor(0.9)
                            .accessibilityLabel("Recorded locations for the whole item. " + recordedLocationScope)
                            .help("Recorded locations for the whole item. Review checks the exact paths before confirmation.")
                    }
                    Button(ignoring ? "Updating…" : ignored ? "Stop ignoring" : "Ignore this item") {
                        let undo = ignored
                        Task {
                            guard !Task.isCancelled, store.client === client, store.cleanupReviewScope == scope,
                                  store.canAnnotateCleanupFindings else { return }
                            ignoring = true
                            await store.ignore(finding, undo: undo)
                            ignoring = false
                        }
                    }.buttonStyle(.borderless).disabled(ignoring || !store.canAnnotateCleanupFindings || store.working)
                    if store.client == nil && finding.canReview {
                        Text("Connect to prepare a review.").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button { showsNote.toggle() } label: { Label("Note", systemImage: !(finding.userNote ?? "").isEmpty ? "note.text" : "square.and.pencil") }
                    .buttonStyle(.borderless).help("Your note").accessibilityLabel("Edit note for \(finding.title)")
                    .popover(isPresented: $showsNote) {
                        NoteEditor(client: store.client, key: "finding:\(finding.id)", initial: finding.userNote ?? "").padding(22).frame(width: 420)
                    }
                if finding.canReview {
                    if store.selectedFindings.isEmpty {
                        CleanupReviewButton(store: store, selection: CleanupReviewSelection([finding]), scope: scope,
                                            title: showsWholeItemScope ? "Remove whole item…" : "Remove this item…",
                                            inspectionKey: inspectionKey)
                            .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(ignoring)
                    }
                } else {
                    Text(finding.cleanupActionTitle).font(.system(size: 14, weight: .medium)).foregroundStyle(EbbTheme.muted)
                        .frame(width: 142, height: 30)
                }
            }.frame(height: CleanupWorkspaceMetrics.footerHeight).padding(.horizontal, CleanupWorkspaceMetrics.inspectorInset)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func openLocations(_ scope: FindingLocationsScope) {
        locationsState.presentation.options = .init(scope: scope, byName: locationsState.presentation.options.byName)
        page = .locations
    }
}
