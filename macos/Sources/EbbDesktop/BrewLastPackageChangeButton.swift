import SwiftUI

struct BrewLastPackageChangeButton: View {
    let change: BrewLastPackageChange
    let showPackage: () -> Void
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label("Last result…", systemImage: "clock.arrow.circlepath")
        }
        .buttonStyle(.borderless)
        .help("Last package result in \(change.installation.rawValue)")
        .popover(isPresented: $showing) {
            VStack(alignment: .leading, spacing: 12) {
                Text(change.title).font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                    .foregroundStyle(change.needsAttention ? EbbTheme.warning : EbbTheme.ink)
                    .lineLimit(3).truncationMode(.middle).help(change.title)
                Text(change.detail).font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(change.installation.rawValue) · \(change.recordedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                Button("View package") { showing = false; showPackage() }.buttonStyle(EbbButtonStyle(tone: .secondary))
            }.padding(20).frame(width: 355, alignment: .leading)
        }
    }
}
