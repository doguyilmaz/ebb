import SwiftUI

struct AppBackgroundHelperRow: View {
    let relationship: AppBackgroundRelationship
    let open: () -> Void
    @State private var expanded = false
    @FocusState private var detailsFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: "app.connected.to.app.below.fill")
                    .font(.system(size: 21)).foregroundStyle(EbbTheme.tide).frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(relationship.item.label).font(.system(size: 15, weight: .medium))
                        .lineLimit(1).truncationMode(.middle).help(relationship.item.label)
                    Text(relationship.item.scope.title + " · " + programStatus)
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button(action: open) { Label("Open helper", systemImage: "arrow.up.right.square") }
                    .controlSize(.regular).fixedSize()
                    .help("Open this configuration in Background helpers")
            }
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    EbbMotion.disclose(reduceMotion: reduceMotion) { expanded.toggle() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold)).frame(width: 12).accessibilityHidden(true)
                        Text(relationship.references.first?.source.title ?? "Configuration reference")
                            .font(EbbTheme.caption).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 26)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(EbbTheme.tide)
                .focused($detailsFocused).modifier(QuietFocusStyle())
                .overlay { RoundedRectangle(cornerRadius: 4).stroke(EbbTheme.tide.opacity(detailsFocused ? 1 : 0), lineWidth: 1).padding(-3) }
                .accessibilityValue(expanded ? "Expanded" : "Collapsed")
                .accessibilityHint(expanded ? "Hide the configuration path and relationship" : "Read the configuration path and relationship")
                if expanded {
                    Text(relationship.item.path).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    BackgroundReferenceDetails(references: relationship.references, showsSource: relationship.references.count > 1)
                }
            }.padding(.leading, 44)
        }.padding(.vertical, 18)
    }

    private var programStatus: String {
        switch relationship.item.status {
        case .targetFound: "Program found"
        case .targetUnavailable: "Program unavailable"
        case .unverified: "Program not verified"
        case .unreadable: "Configuration unreadable"
        }
    }
}
