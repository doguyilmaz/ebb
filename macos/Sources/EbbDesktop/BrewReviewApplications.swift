import EbbRuntime
import SwiftUI

struct BrewReviewApplications: View {
    let applications: [BrewApplication]
    let running: [BrewRunningApplication]
    let checking: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Keep these apps closed").font(EbbTheme.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(applications) { app in
                    let appIsRunning = running.contains(where: app.matches)
                    HStack(alignment: .top, spacing: 12) {
                        InstalledAppIcon(path: app.path, name: app.name, size: 28)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(app.name + (app.version.map { " · " + $0 } ?? ""))
                                .font(EbbTheme.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                            Text(app.path).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Text(checking ? "Checking…" : appIsRunning ? "Running" : app.present ? "Closed" : "Missing")
                            .font(EbbTheme.caption)
                            .foregroundStyle(!checking && appIsRunning ? EbbTheme.warning : EbbTheme.secondary)
                            .frame(width: 72, alignment: .trailing)
                    }
                }
            }
        }
    }
}
