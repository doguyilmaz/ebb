import EbbRuntime
import SwiftUI

struct AppBackgroundHelpersView: View {
    @ObservedObject var state: BackgroundItemsState
    let appPath: String
    let appName: String
    var context: AppBackgroundReferenceContext = .installed
    let close: () -> Void
    let open: (BackgroundItem) -> Bool
    @State private var query = ""
    @State private var navigationUnavailable = false
    @FocusState private var backFocused: Bool

    private func visible(in relationships: [AppBackgroundRelationship]) -> [AppBackgroundRelationship] {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return relationships.filter { words.isEmpty || $0.item.label.localizedCaseInsensitiveContains(words) || $0.item.path.localizedCaseInsensitiveContains(words) }
    }
    private var incomplete: Bool { state.snapshot.map { $0.limited || !$0.unreadableSources.isEmpty } ?? false }

    var body: some View {
        let relationships = AppBackgroundRelationship.matching(path: appPath, context: context, in: state.snapshot)
        let visible = visible(in: relationships)
        return VStack(spacing: 0) {
            HStack(spacing: 16) {
                Button(action: close) { Label("App files", systemImage: "chevron.left") }
                    .buttonStyle(.plain).font(EbbTheme.caption.weight(.semibold)).foregroundStyle(EbbTheme.tide)
                    .focused($backFocused).modifier(QuietFocusStyle())
                    .overlay { RoundedRectangle(cornerRadius: 4).stroke(EbbTheme.tide.opacity(backFocused ? 1 : 0), lineWidth: 1).padding(-4) }
                    .accessibilityLabel("Back to app files").keyboardShortcut(.cancelAction)
                Text(context.title).font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button("Refresh") { state.requestRefresh() }.disabled(state.loading || state.isRunning)
            }.padding(.horizontal, 20).frame(height: 50)
            WorkspaceDivider()
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    InstalledAppIcon(path: appPath, name: appName, size: 30, bundleID: context.historicalIdentifier, cachedOnly: context.historicalIdentifier != nil)
                    Text(appName).font(EbbTheme.body.weight(.medium)).lineLimit(1).truncationMode(.middle).help(appName)
                }
                HStack(spacing: 12) {
                    EbbSearchField(prompt: "Find a configuration", text: $query)
                    Text((visible.count == relationships.count ? relationships.count.formatted() :
                        "\(visible.count.formatted()) of \(relationships.count.formatted())") +
                        (relationships.count == 1 ? " configuration" : " configurations"))
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).monospacedDigit().fixedSize()
                }
            }.padding(.horizontal, 22).padding(.vertical, 14)
            WorkspaceDivider()
            if visible.isEmpty {
                EmptyState(title: emptyTitle, message: emptyMessage, symbol: "app.connected.to.app.below.fill") { EmptyView() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                WorkspaceScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(visible) { relationship in
                            AppBackgroundHelperRow(relationship: relationship) {
                                navigationUnavailable = !open(relationship.item)
                            }
                            WorkspaceDivider()
                        }
                    }.padding(.horizontal, 22)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            WorkspaceDivider()
            HStack(spacing: 12) {
                ZStack {
                    Image(systemName: navigationUnavailable || state.error != nil || incomplete ? "exclamationmark.circle" : "info.circle")
                        .opacity(state.loading ? 0 : 1)
                    if state.loading { ProgressView().controlSize(.small) }
                }.frame(width: 18, height: 18).foregroundStyle(EbbTheme.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(status).font(.system(size: 13, weight: .medium)).lineLimit(2).help(statusDetails)
                    Text(context.explanation)
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.horizontal, 22).frame(height: 78).background(EbbTheme.panel)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
            .task(id: state.revision) {
                navigationUnavailable = false
                await state.load()
            }
    }

    private var status: String {
        if state.loading { return "Reading helper configurations…" }
        if navigationUnavailable { return "Configuration changed · refresh to check again" }
        if state.error != nil { return state.snapshot == nil ? "Couldn’t read configurations · try Refresh" : "Refresh failed · showing the previous result" }
        guard let snapshot = state.snapshot else { return "Configurations haven’t been read yet" }
        return (incomplete ? "Partial result · " : "Read ") + snapshot.checkedAt.formatted(date: .abbreviated, time: .shortened)
    }
    private var statusDetails: String {
        [status, state.error, state.snapshot?.limited == true ? "Read budget reached" : nil,
         state.snapshot?.unreadableSources.isEmpty == false ? "Couldn’t read: " + (state.snapshot?.unreadableSources.map(\.title).joined(separator: ", ") ?? "") : nil].compactMap { $0 }.joined(separator: "\n")
    }
    private var emptyTitle: String {
        if state.loading { return "Reading helper configurations" }
        if !query.isEmpty { return "No matching configurations" }
        if state.snapshot == nil { return state.error == nil ? "Check background helpers" : "Configurations unavailable" }
        return "No references found in this result"
    }
    private var emptyMessage: String {
        if !query.isEmpty { return "Try another helper name or configuration path." }
        return "Checks LaunchAgents and LaunchDaemons for program paths, app arguments and declared associations. Other login items and unrelated helper names may not appear."
    }
}
