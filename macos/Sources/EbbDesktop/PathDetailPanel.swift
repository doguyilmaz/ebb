import EbbCore
import SwiftUI

struct PathDetailPanel: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: PathDetailState
    @ObservedObject private var findings: FindingsState
    let path: String
    let layout: PathDetailLayout
    let dismiss: () -> Void
    let retry: () -> Void
    let review: () -> Void
    let recordedOnly: Bool
    @State private var showsNote = false
    @State private var savedLocationIssue: SavedLocationIssue?

    init(store: EbbStore, state: PathDetailState, path: String, layout: PathDetailLayout = .standard,
         dismiss: @escaping () -> Void, retry: @escaping () -> Void, review: @escaping () -> Void = {}, recordedOnly: Bool = false) {
        self.store = store
        self.state = state
        findings = store.findingsState
        self.path = path
        self.layout = layout
        self.dismiss = dismiss
        self.retry = retry
        self.review = review
        self.recordedOnly = recordedOnly
    }

    private var item: FileItem? { state.phase.details?.item }
    private var protection: CleanupProtection? { item?.cleanupProtection }
    private var name: String { item?.name ?? DiskFormat.locationName(path) }
    private var selected: Bool { store.selectedPaths.contains(path) }
    private var showingSavedData: Bool {
        recordedOnly || store.currentSavedLocationIssue != nil || savedLocationIssue.map { $0.root == store.status?.last?.root } == true
    }
    private var subtitle: String {
        if recordedOnly { return "Saved scan · Recorded details" }
        if showingSavedData { return "Saved scan · Location unavailable" }
        if state.phase.refreshError != nil { return "Showing last details · Refresh failed" }
        guard let details = state.phase.details else { return "Details" }
        if selected, protection == nil { return selectionSubtitle }
        let kind = details.item.kind == "dir" ? "Folder details" : "File details"
        let count = details.findings.count
        return count == 0 ? kind : "\(kind) · \(count) \(count == 1 ? "finding" : "findings")"
    }

    private var suggestionsNeedCheck: Bool {
        !store.selectedFindings.isEmpty && !store.canReviewCleanupFindings
    }

    private var selectionSubtitle: String {
        if suggestionsNeedCheck {
            return findings.read.error == nil ? "Check selected suggestions in Clean up" : "Recheck selected suggestions in Clean up"
        }
        let paths = store.selectedPaths.count
        let suggestions = store.selectedFindings.count
        let browse = "\(paths.formatted()) Browse \(paths == 1 ? "item" : "items")"
        if suggestions == 0 { return browse + " selected for cleanup" }
        return browse + " · \(suggestions.formatted()) cleanup \(suggestions == 1 ? "suggestion" : "suggestions")"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            actions
            WorkspaceDivider().padding(.horizontal, 24)
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let details = state.phase.details {
                        contents(details)
                    } else {
                        statusPanel
                    }
                }.padding(.horizontal, 24).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .font(.system(size: 14)).foregroundStyle(EbbTheme.ink)
        .background(EbbTheme.paper).buttonStyle(EbbButtonStyle())
        .onReceive(store.liveScan.$savedLocationIssue) { savedLocationIssue = $0 }
    }

    private var header: some View {
        HStack(spacing: 16) {
            let isFolder = item.map { $0.kind == "dir" } ?? (layout == .standard)
            Image(systemName: isFolder ? "folder.fill" : "doc")
                .font(.system(size: 25, weight: .medium)).foregroundStyle(EbbTheme.tide)
                .frame(width: 50, height: 50)
                .background(EbbTheme.tide.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(name).font(EbbTheme.title).lineLimit(2).truncationMode(.middle)
                    .fixedSize(horizontal: false, vertical: true).help(name).accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                    .lineLimit(1).help(subtitle)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if let error = state.phase.refreshError {
                Button("Retry details", action: retry).help(error).accessibilityHint(error)
            }
        }.padding(.horizontal, 24).frame(height: 94)
    }

    @ViewBuilder private func contents(_ details: PathExplanation) -> some View {
        if let protection {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: CleanupProtection.symbol).foregroundStyle(EbbTheme.tide).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(protection.title).font(EbbTheme.heading)
                    Text(protection.explanation).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 5)
        }
        evidence(details.item)
        if details.item.kind == "dir" {
            if !details.biggest.isEmpty { largestItems(details.biggest) }
        }
        if !details.findings.isEmpty {
            Divider()
            VStack(alignment: .leading, spacing: 16) {
                Text("What ebb found").font(EbbTheme.heading)
                ForEach(details.findings) { finding in
                    DisclosureGroup {
                        FindingDetailView(store: store, finding: finding, changeIgnore: changeIgnore(for: finding),
                            sourceUnavailable: showingSavedData).padding(.top, 14)
                    } label: {
                        HStack(spacing: 12) {
                            Text(finding.title).fontWeight(.medium).lineLimit(2).truncationMode(.middle)
                                .fixedSize(horizontal: false, vertical: true).help(finding.title)
                            Spacer(minLength: 0)
                            EbbBadge(text: finding.safety)
                        }
                    }
                }
            }
        }
        if !recordedOnly, store.status?.askAvailable == true {
            DisclosureGroup {
                AskView(client: store.client, target: ["path": path]).padding(.top, 14)
            } label: { Label("Ask about this", systemImage: "sparkles") }
        }
        if showsNote || !(details.item.note ?? "").isEmpty {
            NoteEditor(client: store.client, key: "path:\(path)", initial: details.item.note ?? "").id(path)
        } else {
            Button { showsNote = true } label: { Label("Add a note", systemImage: "square.and.pencil") }
                .buttonStyle(.borderless)
        }
    }

    private func changeIgnore(for finding: FindingView) -> (() async -> Void)? {
        guard state.phase.isCurrent, !showingSavedData, let client = store.client else { return nil }
        let scanID = store.status?.last?.id
        return {
            guard self.store.client === client, self.store.status?.last?.id == scanID,
                  !self.store.working, !self.showingSavedData, self.state.canEdit(finding, client: client, path: self.path) else { return }
            await self.store.ignore(finding) { ignored in
                guard self.store.status?.last?.id == scanID else { return }
                self.state.applySavedIgnore(ignored, findingID: finding.id, client: client, path: self.path)
            }
        }
    }

    @ViewBuilder private func evidence(_ item: FileItem) -> some View {
        if item.kind == "dir" && !recordedOnly {
            let summaryWidth: CGFloat = 230
            HStack(alignment: .top, spacing: 0) {
                detailsSummary(item, stacked: true)
                    .frame(width: summaryWidth, alignment: .leading)
                PathFolderAnalysis(state: state, client: store.client, path: path, resultsRevision: store.resultsRevision)
                    .padding(16)
            }
            .overlay(alignment: .leading) {
                WorkspaceDivider(axis: .vertical).offset(x: summaryWidth)
            }
            .modifier(StorageWorkspacePanel())
        } else {
            detailsSummary(item, stacked: false)
                .modifier(StorageWorkspacePanel())
        }
    }

    private func detailsSummary(_ item: FileItem, stacked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PathDetailSummary(item: item, stacked: stacked)
            WorkspaceDivider()
            PathDetailLocation(path: path)
        }.padding(16)
    }

    private var statusPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch state.phase {
            case .idle, .loading:
                ProgressView("Reading details…").frame(maxWidth: .infinity)
            case .unavailable:
                message("Connect to read details", description: "Reconnect to ebb, then open these details again.")
            case .failed(let error):
                message("Details could not be read", description: error)
                Button("Retry", action: retry)
            case .loaded, .refreshing, .refreshFailed:
                EmptyView()
            }
        }.padding(16).frame(maxWidth: .infinity, minHeight: 138)
            .modifier(StorageWorkspacePanel())
    }

    private func largestItems(_ items: [FileItem]) -> some View {
        DisclosureGroup("Largest items") {
            VStack(spacing: 14) {
                ForEach(items) { child in
                    HStack(spacing: 14) {
                        Text(child.name).lineLimit(1).truncationMode(.middle).help(child.path)
                        Spacer(minLength: 0)
                        Text(DiskFormat.bytes(child.alloc)).monospacedDigit().foregroundStyle(EbbTheme.muted)
                        Button { store.revealSavedPath(child.path) } label: { Image(systemName: "arrow.up.forward.square") }
                            .buttonStyle(.borderless).accessibilityLabel("Show \(child.name) in Finder")
                            .disabled(showingSavedData || state.phase.refreshError != nil)
                    }
                }
            }.padding(.top, 14)
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button { store.revealSavedPath(path) } label: { Label("Show in Finder", systemImage: "arrow.up.forward.square") }
                .disabled(item == nil || showingSavedData || state.phase.refreshError != nil)
            if item?.kind == "dir" {
                Button("Browse folder") { dismiss(); Task { await store.openFolder(path) } }
                    .disabled(state.phase.refreshError != nil)
            }
            Spacer(minLength: 16)
            if selected {
                Button("Remove from cleanup") {
                    store.togglePath(path, isProtected: protection != nil)
                }.disabled(item == nil)
            }
            if protection == nil {
                if selected {
                    let count = store.selectedPaths.count + store.selectedFindings.count
                    Button(action: review) {
                        Text("Review \(count.formatted()) selected").frame(minWidth: 144)
                    }.buttonStyle(EbbButtonStyle(tone: .primary))
                        .disabled(showingSavedData || !state.phase.isCurrent || store.client == nil || store.status?.last == nil ||
                                  store.working || store.reviewPlan != nil || suggestionsNeedCheck)
                        .accessibilityValue(subtitle)
                        .help("See every selected item and its cleanup action before confirming.")
                } else {
                    Button { store.togglePath(path, isProtected: protection != nil) } label: {
                        Text("Add to cleanup").frame(minWidth: 144)
                    }.buttonStyle(EbbButtonStyle(tone: .primary))
                        .disabled(showingSavedData || !state.phase.isCurrent)
                }
            }
        }.padding(.horizontal, 24).frame(height: 52)
    }

    private func message(_ title: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(EbbTheme.heading)
            Text(description).foregroundStyle(EbbTheme.muted).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
