import SwiftUI

struct BrewRecentResults: View {
    @ObservedObject var state: BrewState
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Recent package results").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                    Text("Latest result for each package this session")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
                Spacer()
                if let installation = state.selectedInstallation {
                    Text(installation.rawValue).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
            }.padding(20)
            WorkspaceDivider()
            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(state.recentResults) { change in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: change.needsAttention ? "exclamationmark.circle" : (change.confirmed ? "checkmark.circle" : "minus.circle"))
                                .foregroundStyle(change.needsAttention ? EbbTheme.warning : EbbTheme.tide)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(verbatim: change.package.name).font(EbbTheme.heading)
                                    .lineLimit(2).truncationMode(.middle).help(change.package.token)
                                if state.recentResults.contains(where: { $0.package.id != change.package.id && $0.package.name == change.package.name }) {
                                    Text(change.package.id).font(EbbTheme.mono).textSelection(.enabled)
                                }
                                Text(change.resultSummary)
                                    .font(EbbTheme.body)
                                Text(verbatim: change.resultDetail).font(EbbTheme.caption)
                                    .foregroundStyle(EbbTheme.secondary).textSelection(.enabled)
                                if let error = change.errorMessage {
                                    DisclosureGroup("Reported error") {
                                        Text(verbatim: error).font(EbbTheme.body).textSelection(.enabled)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            VStack(alignment: .trailing, spacing: 8) {
                                Text(change.recordedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                Button("View package") {
                                    state.showLastPackageChange(change)
                                    close()
                                }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                                    .accessibilityLabel("View package " + change.package.token)
                            }
                        }.padding(.vertical, 12)
                        WorkspaceDivider()
                    }
                }.padding(.horizontal, 20)
            }
            WorkspaceDivider()
            HStack {
                Spacer()
                Button("Done", action: close).keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 20).padding(.vertical, 12)
        }
        .frame(width: 584, height: min(458, 150 + 112 * CGFloat(state.recentResults.count)))
        .background(EbbTheme.paper)
    }
}
