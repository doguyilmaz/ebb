import EbbCore
import SwiftUI

struct ApplicationIdentityDetails: View {
    let app: ApplicationMetadata
    let signature: ApplicationSignature?
    @State private var section: ApplicationIdentitySection

    init(app: ApplicationMetadata, signature: ApplicationSignature?, section: ApplicationIdentitySection = .details) {
        self.app = app; self.signature = signature; _section = State(initialValue: section)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("App details").font(.system(size: 18, weight: .semibold))
            Picker("App details section", selection: $section) {
                ForEach(ApplicationIdentitySection.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if section == .details { details } else { groups }
                }.font(.system(size: 14)).frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 14)
            }
            Text(section == .groups ? "Group files stay kept because other apps can share them." : "Signing metadata only. App integrity and notarization aren’t verified.")
                .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                .frame(height: 34, alignment: .topLeading)
        }.padding(22).frame(width: 450, height: 390).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
    }
    @ViewBuilder private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Signing information").font(.system(size: 15, weight: .semibold))
            if let signature {
                switch signature.state {
                case "unsigned": Text("No code signature reported")
                case "recorded":
                    Text(signature.adHoc ? "Local signature (ad hoc)" : "Code signature recorded")
                    if signature.metadataChecked { Text("Signature metadata checked offline").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary) }
                    if let signer = signature.signer, !signer.isEmpty { field("Certificate name", signer) }
                    if let team = signature.team, !team.isEmpty { field("Developer team", team) }
                    if let identifier = signature.identifier, identifier != app.bundleId { field("Signing identifier", identifier) }
                default: Text("Signing details couldn’t be read").foregroundStyle(EbbTheme.secondary)
                }
            } else { Text("Check this app’s files to read its signing details.").foregroundStyle(EbbTheme.secondary) }
        }
        Divider()
        field("Bundle ID", app.bundleId)
        field("Location", app.path)
    }
    @ViewBuilder private var groups: some View {
        if let signature, signature.state == "recorded" {
            Text("\(signature.groups.count) reported app group\(signature.groups.count == 1 ? "" : "s")").font(.system(size: 15, weight: .semibold))
            if !signature.complete { Text("Some group details couldn’t be read.").foregroundStyle(EbbTheme.secondary) }
            ForEach(Array(signature.groups.enumerated()), id: \.offset) { _, group in Text(group).textSelection(.enabled) }
        } else { Text(signature == nil ? "Check this app’s files to read its shared groups." : "No shared-group details available").foregroundStyle(EbbTheme.secondary) }
    }
    private func field(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
            Text(value).font(.system(size: 14)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }
}
