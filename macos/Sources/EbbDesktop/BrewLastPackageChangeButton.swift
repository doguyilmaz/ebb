import SwiftUI

struct BrewLastPackageChangeButton: View {
    let change: BrewLastPackageChange
    var title = "Last result…"
    var actionTitle = "View package"
    var showPackage: (() -> Void)?
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label(title, systemImage: "clock.arrow.circlepath")
                .foregroundStyle(change.needsAttention ? EbbTheme.warning : EbbTheme.tide)
                .lineLimit(1)
        }
        .buttonStyle(.borderless)
        .help("\(change.title) · \(change.installation.rawValue)")
        .popover(isPresented: $showing) {
            VStack(alignment: .leading, spacing: 12) {
                Text(change.title).font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                    .foregroundStyle(change.needsAttention ? EbbTheme.warning : EbbTheme.ink)
                    .lineLimit(3).truncationMode(.middle).help(change.title)
                Text(change.detail).font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(change.installation.rawValue) · \(change.recordedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                if let message = change.errorMessage {
                    DisclosureGroup("Reported error") {
                        WorkspaceScrollView {
                            Text(verbatim: message).font(EbbTheme.body).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }.frame(height: 106)
                    }
                }
                if let showPackage {
                    Button(actionTitle) { showing = false; showPackage() }
                        .buttonStyle(EbbButtonStyle(tone: .secondary))
                }
            }.padding(20).frame(width: 355, alignment: .leading)
        }
    }
}
