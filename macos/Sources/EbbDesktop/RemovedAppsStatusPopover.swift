import EbbCore
import SwiftUI

struct RemovedAppsStatusPopover: View {
    @ObservedObject var state: RemovedAppsState
    var startsOnLaunch = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("App watch").font(EbbTheme.heading)
            Text(startsOnLaunch
                 ? "A fresh watch starts each time ebb opens. Stop & forget turns it off and clears this session’s observations."
                 : "App watch runs for this session. Stopping forgets its observations and keeps your files.")
                .font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
            if let checked = state.session?.checkedDate {
                HStack {
                    Text("Last checked").foregroundStyle(EbbTheme.secondary)
                    Spacer(minLength: 12)
                    Text(checked, format: .dateTime.day().month(.abbreviated).hour().minute()).monospacedDigit()
                }.font(.system(size: 13)).lineLimit(1)
            }
            Divider()
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let message = message {
                        Text(message).font(.system(size: 14)).textSelection(.enabled)
                    }
                    if let details = state.watchDetails {
                        DisclosureGroup("More details") { Text(details).font(.system(size: 14)).textSelection(.enabled).padding(.top, 8) }.font(.system(size: 14))
                    }
                    Text(state.session == nil ? "App locations appear after the first check." : "Checked locations")
                        .font(.system(size: 14, weight: state.session == nil ? .regular : .semibold))
                    ForEach(Array(Set(state.session?.locations ?? [])).sorted(), id: \.self) { path in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(path).font(.system(size: 14)).textSelection(.enabled)
                            if state.omittedPaths.contains(path) { Text("Use Check now for this location").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary) }
                        }
                    }
                    ForEach(Array((state.session?.issues ?? []).enumerated()), id: \.offset) { _, issue in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(issue.path).font(.system(size: 13, weight: .medium)).textSelection(.enabled)
                            Text(issue.message).font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 14)
            }
            Divider()
            Text(state.session == nil ? "Nothing is removed automatically. You choose any files to review." : "Not found here can also mean moved elsewhere. Files are checked again before you choose what to remove.")
                .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(22).frame(width: 430, height: 430).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
    }
    private var message: String? {
        switch state.phase {
        case .waiting: "Waiting for the current task to finish before preparing app watch."
        case .failed(let value), .needsRefresh(let value): value
        default: nil
        }
    }
}
