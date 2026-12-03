import EbbRuntime
import SwiftUI

struct BackgroundControlReviewView: View {
    let review: BackgroundControlReview
    let allowed: Bool
    let run: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var pausing: Bool { review.action == .pause }

    private var actionDescription: String {
        if pausing {
            return "If this helper is loaded, ebb unloads it. It will stay paused for your account after login or restart."
        }
        return "ebb allows startup for your account and asks macOS to load this helper. Its configured commands may run immediately."
    }

    private var impact: String {
        if review.item.hasAmbiguousAppAssociation {
            return "macOS reported several possible app locations for the same identifier. Check the app references before changing this helper."
        }
        if review.item.referencesMultipleApps {
            return pausing ? "Save work in the referenced apps before pausing." : "Background work may resume in the referenced apps."
        }
        return pausing ? "Save your work first. Features that use this helper may stop." : "macOS decides when the helper runs."
    }

    private var referencedApps: String {
        var seen = Set<String>()
        return review.item.applicationReferences.compactMap { reference in
            let name = reference.applicationPath.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent }
                ?? reference.declaredIdentifier
            guard let name, seen.insert(name).inserted else { return nil }
            return name
        }.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label {
                Text(pausing ? "Pause this helper?" : "Resume this helper?")
            } icon: {
                Image(systemName: pausing ? "pause.circle" : "play.circle")
                    .foregroundStyle(pausing ? EbbTheme.orange : EbbTheme.tide)
            }.font(EbbTheme.title).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 5) {
                Text(review.item.title).font(EbbTheme.heading.weight(.medium)).lineLimit(2).truncationMode(.middle).help(review.item.title)
                if review.item.title != review.item.label {
                    Text(review.item.label).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(actionDescription)
                Text(impact).foregroundStyle(EbbTheme.secondary)
            }.font(EbbTheme.body).fixedSize(horizontal: false, vertical: true)

            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if review.item.referencesMultipleApps {
                        location("Apps referenced in the last inventory", symbol: "square.on.square", path: referencedApps)
                    }
                    location("Configuration", symbol: "doc.text", path: review.item.path)
                    location("Target program", symbol: "terminal", path: review.targetProgram)
                }.padding(.vertical, 4).padding(.trailing, 14)
            }.frame(height: review.item.referencesMultipleApps ? 146 : 100)

            Text("The files stay in place. If you stop the request midway, check the current status before retrying.")
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Go back") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if pausing { Button("Pause helper", role: .destructive, action: run).buttonStyle(.bordered).disabled(!allowed) }
                else { Button("Resume helper", action: run).buttonStyle(EbbButtonStyle(tone: .primary)).keyboardShortcut(.defaultAction).disabled(!allowed) }
            }.padding(.top, 4)
        }.padding(28).frame(width: 550).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
    }

    private func location(_ title: String, symbol: String, path: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(EbbTheme.secondary).frame(width: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                Text(path).font(EbbTheme.body).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
