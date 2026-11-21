import SwiftUI

struct MaintenanceReviewView: View {
    let demo: Bool
    var busy=false
    let run: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            EbbLabel(text: "Finder previews")
            Text("Refresh previews?").font(.system(size: 25, weight: .semibold))
            Text("macOS will reset its generated thumbnails and reload Quick Look preview generators.")
                .font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 14) {
                iconRow("doc", "Your documents stay in place.")
                iconRow("arrow.clockwise", "Previews are recreated the next time you use them.")
            }.font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
            if demo {
                iconRow("info.circle", "Demo is preview-only. No system maintenance will run.")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.tide)
            }
            if busy && !demo {
                Text("Finish the current task before refreshing previews.").font(.system(size:13)).foregroundStyle(EbbTheme.orange)
            }
            HStack {
                Button("Go back") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Refresh previews") { dismiss(); run() }
                    .buttonStyle(EbbButtonStyle(tone: .primary)).keyboardShortcut(.defaultAction).disabled(demo || busy)
            }.padding(.top, 6)
        }.padding(28).frame(width: 530).foregroundStyle(EbbTheme.ink)
            .background(EbbTheme.paper).buttonStyle(EbbButtonStyle())
    }

    private func iconRow(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).frame(width: 16, alignment: .center).accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
