import EbbRuntime
import SwiftUI

struct BrewReviewView: View {
    let review: BrewReview
    let allowed: Bool
    let run: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Label(review.package == nil ? "Refresh the Homebrew catalog" : "Update \(review.package!.name)", systemImage: review.package == nil ? "arrow.clockwise" : "shippingbox")
                .font(.system(size: 23, weight: .semibold)).lineLimit(2).truncationMode(.middle).help(review.package?.name ?? "Refresh the Homebrew catalog")
            if let package = review.package {
                VStack(alignment: .leading, spacing: 8) {
                    ScrollView { Text(package.installed.joined(separator: ", ") + " → " + (package.available ?? "Unknown version")).font(.system(size: 16, weight: .medium)).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }.frame(height: 64)
                    Text(package.token).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).textSelection(.enabled)
                }
                Text("Homebrew may also install or update dependencies and repair dependent packages. Package scripts can change settings or services. Automatic cleanup and autoremove are disabled.")
                    .font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                Text("Stopping won’t roll back completed changes. This operation has no Undo in ebb.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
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
                Button(review.package == nil ? "Refresh catalog" : "Update package") { run() }.buttonStyle(EbbButtonStyle(tone: .primary)).keyboardShortcut(.defaultAction).disabled(!allowed)
            }.padding(.top, 4)
        }.padding(28).frame(width: 550).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
    }
}
