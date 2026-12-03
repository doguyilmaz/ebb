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
    private var name: String {
        if let name = item?.name, !name.isEmpty, !name.contains("/") { return name }
        return DiskFormat.locationName(path)
    }
    private var selected: Bool { store.selectedPaths.contains(path) }
    private var selectionCount: Int { store.selectedPaths.count + store.selectedFindings.count }
    private var showingSavedData: Bool {
        recordedOnly || store.currentSavedLocationIssue != nil || savedLocationIssue.map { $0.root == store.status?.last?.root } == true
    }
    private var allowsLiveActions: Bool {
        item?.onlineOnly != true && !showingSavedData && state.ownsCurrentDetails(client: store.client, path: path)
    }
    private var subtitle: String {
        if item?.onlineOnly == true { return "Metadata available" }
        if recordedOnly { return "Saved scan · Recorded details" }
        if showingSavedData { return "Saved scan · Location unavailable" }
        if state.phase.refreshError != nil { return "Showing last details · Refresh failed" }
        guard let details = state.phase.details else { return "Details" }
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
        if paths == 0 { return "\(suggestions.formatted()) cleanup \(suggestions == 1 ? "suggestion" : "suggestions")" }
        if suggestions == 0 { return browse + " selected for cleanup" }
        return browse + " · \(suggestions.formatted()) cleanup \(suggestions == 1 ? "suggestion" : "suggestions")"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let item {
                evidence(item).padding(.horizontal, 24)
            }
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: layout == .file ? 12 : 16) {
                    if let details = state.phase.details {
                        contents(details)
                    } else {
                        statusPanel
                    }
                }.padding(.horizontal, 24).padding(.vertical, layout == .file ? 10 : 12)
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
        if details.item.kind == "dir" {
            if !recordedOnly, !details.item.onlineOnly {
                PathFolderAnalysis(state: state, client: store.client, path: path, resultsRevision: store.resultsRevision)
                    .padding(16).modifier(StorageWorkspacePanel())
            }
            if !details.biggest.isEmpty { largestItems(details.biggest) }
        }
        if !details.findings.isEmpty {
            Divider()
            VStack(alignment: .leading, spacing: 16) {
                Text("What ebb found").font(EbbTheme.heading)
                ForEach(details.findings) { finding in
                    DisclosureGroup {
                        FindingDetailView(store: store, finding: finding, changeIgnore: changeIgnore(for: finding),
                            sourceUnavailable: !allowsLiveActions).padding(.top, 14)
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
        if !recordedOnly, !details.item.onlineOnly, store.status?.askAvailable == true {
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

    private func evidence(_ item: FileItem) -> some View {
        let openFolder: (() -> Void)? = item.kind == "dir" && !item.usesRecordedDetails ? { browseFolder() } : nil
        let reveal: (() -> Void)? = item.usesRecordedDetails ? nil : { if allowsLiveActions { store.revealSavedPath(path) } }
        return VStack(alignment: .leading, spacing: 0) {
            PathDetailLocation(path: path, showInFinder: reveal,
                openFolder: openFolder,
                canReveal: allowsLiveActions, canBrowse: canBrowseFolder)
                .padding(.horizontal, 16).padding(.vertical, 12)
            WorkspaceDivider().padding(.horizontal, 16)
            PathDetailSummary(item: item).padding(.horizontal, 16).padding(.vertical, 14)
            if let protection {
                WorkspaceDivider().padding(.horizontal, 16)
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: CleanupProtection.symbol).foregroundStyle(EbbTheme.tide).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(protection.title).font(EbbTheme.heading)
                        Text(protection.explanation).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            if protection == nil || selectionCount > 0 {
                WorkspaceDivider().padding(.horizontal, 16)
                selectionBar
            }
        }.modifier(StorageWorkspacePanel())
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
                            .disabled(!allowsLiveActions)
                    }
                }
            }.padding(.top, 14)
        }
    }

    private var selectionBar: some View {
        HStack(spacing: 12) {
            if selected {
                Button("Remove from cleanup") {
                    store.togglePath(path, isProtected: protection != nil)
                }.disabled(item == nil)
            } else if selectionCount > 0, protection == nil {
                Button(item?.kind == "dir" ? "Add this folder" : "Add this file", action: addToCleanup)
                    .disabled(!allowsLiveActions || store.working)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 2) {
                let scope = selectionCount > 0 ? selectionSubtitle : ""
                Text(scope).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(1).help(scope).frame(height: 16).accessibilityHidden(selectionCount == 0)
                Group {
                    if selectionCount > 0, !selected || protection == nil {
                        Button(action: review) {
                            Text(store.resumableSelectionReview != nil ? "Resume review…" : "Review \(selectionCount.formatted()) selected").frame(minWidth: 144)
                        }.disabled(!allowsLiveActions || store.status?.last == nil ||
                            store.working || store.reviewPlan != nil || suggestionsNeedCheck)
                            .accessibilityValue(scope)
                            .help("See every selected item and its cleanup action before confirming.")
                    } else if selectionCount == 0, protection == nil {
                        Button(action: addToCleanup) {
                            Text("Add to cleanup").frame(minWidth: 144)
                        }.disabled(!allowsLiveActions || store.working)
                    } else {
                        Color.clear.frame(height: 24).accessibilityHidden(true)
                    }
                }
                .buttonStyle(EbbButtonStyle(tone: .primary)).fixedSize()
            }
        }.padding(.horizontal, 16).frame(height: 60)
    }

    private func addToCleanup() {
        guard allowsLiveActions, protection == nil, !store.working else { return }
        store.togglePath(path)
    }

    private var canBrowseFolder: Bool { state.phase.refreshError == nil && (showingSavedData || allowsLiveActions) }

    private func browseFolder() {
        guard canBrowseFolder else { return }
        dismiss()
        Task { await store.openFolder(path) }
    }

    private func message(_ title: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(EbbTheme.heading)
            Text(description).foregroundStyle(EbbTheme.muted).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
