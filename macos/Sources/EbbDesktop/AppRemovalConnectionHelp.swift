import SwiftUI

struct AppRemovalConnectionHelp: View {
    let version: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("App removal is unavailable").font(.system(size: 16, weight: .semibold))
            Text("This window is connected to ebb \(version).")
                .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).textSelection(.enabled)
            Text("Close the older ebb app or update its background service, then reconnect to use app removal.")
                .font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
        }.padding(20).frame(width: 360, alignment: .leading)
            .foregroundStyle(EbbTheme.ink).background(EbbTheme.panel)
            .modifier(PopoverInitialFocusReset())
    }
}
