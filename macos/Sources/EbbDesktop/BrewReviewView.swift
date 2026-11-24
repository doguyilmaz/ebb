import EbbRuntime
import SwiftUI

struct BrewReviewView: View {
    let review: BrewReview
    let allowed: Bool
    var context: BrewReviewContext = .packages
    var running: [BrewRunningApplication] = []
    var checkingActivity = false
    var quit: () -> Void = {}
    let run: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showNotes = false
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Label(title, systemImage: symbol)
                .font(EbbTheme.title).lineLimit(2).truncationMode(.middle).help(review.package?.name ?? "Refresh the Homebrew catalog")
            if let package = review.package {
                VStack(alignment: .leading, spacing: 8) {
                    WorkspaceScrollView { Text(versions(package)).font(.system(size: 16, weight: .medium)).frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 14).textSelection(.enabled) }.frame(height: package.installed.joined(separator: ", ").count + (package.available?.count ?? 0) > 60 ? 64 : 24)
                    Text(package.token).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).textSelection(.enabled)
                }
                if !review.applications.isEmpty {
                    BrewReviewApplications(applications: review.applications, running: running, checking: checkingActivity, quit: quit)
                }
                if review.action.operation == .upgrade {
                    Text(package.kind == .cask ? "Homebrew will replace the installed package and may install dependencies or run installer and service steps. Save your work and keep the listed apps closed until it finishes. Automatic cleanup is disabled." : "Homebrew may also install or update dependencies and repair dependent packages. Package scripts can change settings or services. Automatic cleanup and autoremove are disabled.")
                        .font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                    Text("Stopping won’t roll back completed changes. This operation has no Undo in ebb.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                } else { BrewManagementReviewDetails(action: review.action) }
                if let notes = package.cask?.notes, !notes.isEmpty { Button("Package notes…") { showNotes = true }.font(.system(size: 13)).popover(isPresented: $showNotes) { BrewPackageNotes(text: notes) } }
            } else {
                Text("Refresh Homebrew, taps and package metadata from configured sources. Homebrew may also migrate renamed or moved packages. Completed changes can remain if you stop.")
                    .font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Homebrew installation").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                Text(review.executable).font(.system(size: 13)).textSelection(.enabled).lineLimit(2)
            }
            HStack {
                Button("Go back") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if checkingActivity {
                    Text("Checking running apps…").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
                if review.action.operation == .remove {
                    Button("Remove package", role: .destructive, action: run).buttonStyle(.bordered).disabled(!canRun)
                } else {
                    Button(confirmTitle, action: run).buttonStyle(EbbButtonStyle(tone: .primary)).keyboardShortcut(.defaultAction).disabled(!canRun)
                }
            }.padding(.top, 4)
        }.padding(28).frame(width: 550).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
    }
    private var canRun: Bool {
        allowed && !checkingActivity && review.action.canPerform && !running.contains { current in review.applications.contains { $0.matches(current) } }
    }
    private var title: String {
        guard let package = review.package else { return context.catalogTitle }
        switch review.action {
        case .pin: return "Keep \(package.name)’s version"
        case .unpin: return "Allow updates for \(package.name)"
        case .remove: return "Remove \(package.name)?"
        default: return "Update \(package.name)"
        }
    }
    private var symbol: String {
        switch review.action {
        case .refreshCatalog: "arrow.clockwise"
        case .pin: "pin"
        case .unpin: "pin.slash"
        case .remove: "trash"
        case .upgrade: "shippingbox"
        }
    }
    private var confirmTitle: String {
        switch review.action {
        case .refreshCatalog: context.catalogAction
        case .pin: "Keep this version"
        case .unpin: "Allow Homebrew updates"
        default: "Update package"
        }
    }
    private func versions(_ package: BrewPackage) -> String {
        let installed = package.installed.joined(separator: ", ")
        return review.action.operation == .upgrade ? installed + " → " + (package.available ?? "Unknown version") : "Installed · " + installed
    }
}
