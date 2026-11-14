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
                Label("Your documents stay in place.", systemImage: "doc")
                Label("Previews are recreated the next time you use them.", systemImage: "arrow.clockwise")
            }.font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
            if demo {
                Label("Demo is preview-only. No system maintenance will run.", systemImage: "info.circle")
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
}
