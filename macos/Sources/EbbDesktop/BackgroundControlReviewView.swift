import EbbRuntime
import SwiftUI

struct BackgroundControlReviewView: View {
    let review: BackgroundControlReview
    let allowed: Bool
    let run: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label(review.action == .pause ? "Pause this helper?" : "Resume this helper?", systemImage: review.action == .pause ? "pause.circle" : "play.circle")
                .font(.system(size: 23, weight: .semibold))
            VStack(alignment: .leading, spacing: 6) {
                Text(review.item.title).font(.system(size: 17, weight: .medium)).lineLimit(2).truncationMode(.tail).help(review.item.title)
                Text(review.item.label).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
            }
            Text(review.action == .pause ? "Pause startup for your account and unload this helper if it is loaded. Some app features or background work may stop. Save your work first." : "Allow this helper for your account and ask macOS to load its configuration. It may start background work or its configured commands. macOS decides when it runs.")
                .font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                Text("Target program").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                WorkspaceScrollView { Text(review.item.executable ?? "Unknown").font(.system(size: 14)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 14) }.frame(height: 70)
                Text("Configuration").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                WorkspaceScrollView { Text(review.item.path).font(.system(size: 14)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 14) }.frame(height: 52)
            }
            Text("Configuration files are kept. Startup settings persist across login and restart. A stopped request can leave an earlier step applied; check the status again before retrying.")
                .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Go back") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if review.action == .pause { Button("Pause helper", role: .destructive, action: run).buttonStyle(.bordered).disabled(!allowed) }
                else { Button("Resume helper", action: run).buttonStyle(EbbButtonStyle(tone: .primary)).keyboardShortcut(.defaultAction).disabled(!allowed) }
            }.padding(.top, 4)
        }.padding(28).frame(width: 550).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
    }
}
