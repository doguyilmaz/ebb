import SwiftUI

struct ScanWelcomeView: View {
    @ObservedObject var store: EbbStore

    var body: some View {
        VStack(spacing: 24) {
            Image(nsImage: NSApplication.shared.applicationIconImage).resizable().interpolation(.high).frame(width: 88, height: 88)
            VStack(spacing: 10) {
                Text("See what is taking up space.").font(.system(size: 28, weight: .medium))
                Text("Scan your Mac, find the files you no longer need,\nand review what to remove.")
                    .font(.system(size: 15)).foregroundStyle(EbbTheme.muted).multilineTextAlignment(.center).lineSpacing(4)
            }
            HStack(spacing: 12) {
                Button("Choose a folder…") { Task { await store.browseForScan() } }.controlSize(.large)
                Button("Start scan") { Task { await store.scan(full: true) } }
                    .buttonStyle(.borderedProminent).controlSize(.large).tint(EbbTheme.tide)
            }.disabled(store.working)
            Text("Scanning never removes files.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
