import SwiftUI

struct AppBackgroundHelperRow: View {
    let relationship: AppBackgroundRelationship
    let open: () -> Void
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: "app.connected.to.app.below.fill")
                    .font(.system(size: 21)).foregroundStyle(EbbTheme.violet).frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(relationship.item.label).font(.system(size: 15, weight: .medium))
                        .lineLimit(1).truncationMode(.middle).help(relationship.item.label)
                    Text(relationship.item.scope.title + " · " + programStatus)
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button("View helper", action: open).controlSize(.regular)
                    .help("Open this configuration in Background helpers")
            }
            DisclosureGroup(isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(relationship.item.path).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    BackgroundReferenceDetails(references: relationship.references, showsSource: relationship.references.count > 1)
                }.padding(.top, 10)
            } label: {
                Text(relationship.references.first?.source.title ?? "Configuration reference")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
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
