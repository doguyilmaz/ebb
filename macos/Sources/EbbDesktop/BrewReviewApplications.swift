import EbbRuntime
import SwiftUI

struct BrewReviewApplications: View {
    let applications: [BrewApplication]
    let running: [BrewRunningApplication]
    let checking: Bool
    let quit: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Keep these apps closed").font(.system(size: 14, weight: .medium))
                Spacer()
                if isRunning { Button("Quit apps", action: quit).font(.system(size: 13)).disabled(checking) }
            }.frame(height: 28)
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(applications) { app in
                        let appIsRunning = running.contains(where: app.matches)
                        HStack(spacing: 12) {
                            InstalledAppIcon(path: app.path, name: app.name, size: 28)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(app.name + (app.version.map { " · " + $0 } ?? "")).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle).help(app.name)
                                Text(app.path).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle).help(app.path).textSelection(.enabled)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            Text(checking ? "Checking…" : appIsRunning ? "Running" : app.present ? "Closed" : "Missing")
                                .font(.system(size: 12))
                                .foregroundStyle(!checking && appIsRunning ? EbbTheme.orange : EbbTheme.secondary)
                                .frame(width: 72, alignment: .trailing)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 12)
            }.frame(height: applications.count == 1 ? 48 : 108)
        }
    }
    private var isRunning: Bool { running.contains { current in applications.contains { $0.matches(current) } } }
}
