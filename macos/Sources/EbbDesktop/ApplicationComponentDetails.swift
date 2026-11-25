import EbbCore
import SwiftUI

struct ApplicationComponentDetails: View {
    let observation: ApplicationIdentityObservation

    var body: some View {
        if let report = observation.components {
            LazyVStack(alignment: .leading, spacing: 12) {
                if report.items.isEmpty && report.complete {
                    Text("No components found in the folders checked.").foregroundStyle(EbbTheme.secondary)
                }
                if !report.complete {
                    Label("Some components couldn’t be checked.", systemImage: "exclamationmark.circle")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.warning)
                }
                ForEach(report.items) { item in component(item) }
                if !report.issues.isEmpty {
                    DisclosureGroup("Check notes") {
                        ForEach(Array(report.issues.enumerated()), id: \.offset) { _, issue in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(issue.message)
                                Text(issue.path).font(EbbTheme.mono).textSelection(.enabled)
                            }.foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 10)
                        }
                    }
                }
            }
        } else {
            Text(observation.wasChecked ? "Component details weren’t available for this check." : "Check this app’s files to see its components.")
                .foregroundStyle(EbbTheme.secondary)
        }
    }

    private func component(_ item: ApplicationEmbeddedComponents.Item) -> some View {
        DisclosureGroup {
            Text(item.path).font(EbbTheme.mono).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(EbbTheme.body.weight(.semibold)).lineLimit(2).truncationMode(.middle).help(item.name)
                Text(kind(item.kind)).font(EbbTheme.caption).foregroundStyle(EbbTheme.tide)
                Text(item.bundleId).font(EbbTheme.mono).textSelection(.enabled)
                    .lineLimit(1).truncationMode(.middle).help(item.bundleId)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(12).modifier(StorageWorkspacePanel())
    }

    private func kind(_ key: String) -> String {
        switch key {
        case "login-item": "Login item"
        case "xpc-service": "XPC service"
        case "extension": "Plug-in or extension"
        case "helper-app": "Helper app"
        default: "Bundled component"
        }
    }
}
