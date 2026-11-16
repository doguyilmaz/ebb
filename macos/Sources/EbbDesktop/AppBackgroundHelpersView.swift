import EbbRuntime
import SwiftUI

struct AppBackgroundHelpersView: View {
    @ObservedObject var state: BackgroundItemsState
    let appPath: String
    let appName: String
    var context: AppBackgroundReferenceContext = .installed
    let open: (BackgroundItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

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
                InstalledAppIcon(path: appPath, name: appName, size: 42)
                VStack(alignment: .leading, spacing: 5) {
                    Text(context.title).font(.system(size: 22, weight: .semibold))
                    Text(appName).font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).lineLimit(1).help(appName)
                }
                Spacer(minLength: 12)
                Button("Refresh") { state.requestRefresh() }.disabled(state.loading || state.isRunning)
            }.padding(24)
            HStack(spacing: 12) {
                EbbSearchField(prompt: "Find a configuration", text: $query)
                Text((visible.count == relationships.count ? "\(relationships.count)" : "\(visible.count) of \(relationships.count)") + " \(relationships.count == 1 ? "reference" : "references")")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).monospacedDigit().fixedSize()
            }.padding(.horizontal, 24).padding(.bottom, 16)
            Divider()
            if visible.isEmpty {
                EmptyState(title: emptyTitle, message: emptyMessage, symbol: "app.connected.to.app.below") { EmptyView() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                WorkspaceScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(visible) { relationship in
                            AppBackgroundHelperRow(relationship: relationship) {
                                dismiss(); open(relationship.item)
                            }
                            Divider()
                        }
                    }.padding(.horizontal, 24)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            HStack(spacing: 12) {
                ZStack {
                    Image(systemName: state.error != nil || incomplete ? "exclamationmark.circle" : "info.circle")
                        .opacity(state.loading ? 0 : 1)
                    if state.loading { ProgressView().controlSize(.small) }
                }.frame(width: 18, height: 18).foregroundStyle(EbbTheme.secondary)
                VStack(alignment: .leading, spacing: 5) {
                    Text(status).font(.system(size: 13, weight: .medium)).lineLimit(2).help(statusDetails)
                    Text(context.explanation)
                        .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.bordered).controlSize(.large)
            }.padding(.horizontal, 24).frame(height: 92).background(EbbTheme.panel)
        }.frame(width: 760, height: 560).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
            .task(id: state.revision) { await state.load() }
    }

    private var status: String {
        if state.loading { return "Reading helper configurations…" }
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
