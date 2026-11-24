import EbbCore
import SwiftUI

struct InstalledAppRemovalFooter: View {
    let app: InstalledApp
    let selected: Set<String>
    let bytes: UInt64
    let running: Bool
    let working: Bool
    let supportsRemoval: Bool
    let canReconnect: Bool
    let engineVersion: String
    var hiddenSelectedCount = 0
    var checkingActivity = false
    let review: () -> Void
    let quit: () -> Void
    let reconnect: () -> Void
    @State private var showsConnectionHelp = false

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(selected.count.formatted()) selected · \(DiskFormat.bytes(bytes))")
                    .font(.system(size: 15, weight: .semibold)).monospacedDigit()
                HStack(spacing: 6) {
                    Text((hiddenSelectedCount > 0 ? "\(hiddenSelectedCount) selected outside this view · " : "") + hint).font(.system(size: 13)).lineLimit(2)
                    if !app.apple, !supportsRemoval {
                        Button { showsConnectionHelp = true } label: { Image(systemName: "info.circle") }
                            .buttonStyle(.borderless).accessibilityLabel("Why app removal is unavailable")
                            .popover(isPresented: $showsConnectionHelp) { AppRemovalConnectionHelp(version: engineVersion) }
                    }
                }.foregroundStyle(!app.apple && (!supportsRemoval || running) ? EbbTheme.orange : EbbTheme.muted)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if !app.apple, !supportsRemoval {
                Button("Reconnect", action: reconnect).controlSize(.large).disabled(!canReconnect)
            } else if !app.apple, running {
                Button("Quit app", action: quit).controlSize(.large).help("Ask \(app.name) to quit normally")
            }
            Button(selected.isEmpty || selected.contains(app.path) ? "Review removal…" : "Review app data…", action: review)
                .buttonStyle(.borderedProminent).controlSize(.large).tint(EbbTheme.tideFill)
                .disabled(selected.isEmpty || working || checkingActivity || running || app.apple || !supportsRemoval)
        }.padding(.horizontal, 20).frame(height: AppWorkspaceMetrics.footerHeight).background(EbbTheme.panel)
    }

    private var hint: String {
        if app.apple { return "Apple apps and their data stay on your Mac." }
        if !supportsRemoval { return "App removal needs a newer ebb" }
        if checkingActivity { return "Checking which apps are running…" }
        if running { return "Quit this app before reviewing removal" }
        if selected.isEmpty { return "Select files above to review removal" }
        if !selected.contains(app.path) { return "App stays · selected data moves to Trash" }
        return selected.count == 1 ? "App moves to Trash" : "App and selected data move to Trash"
    }
}
