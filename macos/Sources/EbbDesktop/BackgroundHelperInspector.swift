import EbbRuntime
import SwiftUI

struct BackgroundHelperInspector: View {
    let item: BackgroundItem
    let checked: BackgroundLaunchState?
    let enabled: Bool
    let reveal: (String) -> Void
    let check: () -> Void
    let prepare: (BackgroundControlAction) -> Void
    private var supported: Bool {
        let label = item.label.lowercased()
        return item.scope != .systemDaemons && item.status != .unreadable && item.executable != nil && label != "com.apple" && !label.hasPrefix("com.apple.") && label != "com.doguyilmaz.ebb" && !label.hasPrefix("com.doguyilmaz.ebb.")
    }
    var body: some View {
        VStack(spacing: 0) {
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.title).font(.system(size: 23, weight: .semibold)).lineLimit(2).truncationMode(.tail).help(item.title)
                        Text(item.label).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).textSelection(.enabled)
                    }
                    if let checked {
                        HStack(spacing: 24) {
                            field("This session", checked.loaded ? "Loaded by macOS" : "Not loaded")
                            field("At startup", checked.startupAllowed ? "Allowed" : "Paused")
                        }
                        Text("Loaded helpers can wait for a timer or an app request. Loaded doesn’t always mean running.")
                            .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(supported ? "Check its current macOS status before making changes." : "Review this configuration here. Use the app’s own settings or Login Items settings to manage it.")
                            .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Divider()
                    field("Installed for", item.scope.title)
                    if !item.applicationReferences.isEmpty {
                        DisclosureGroup("App references · ownership unverified") {
                            BackgroundReferenceDetails(references: item.applicationReferences).padding(.top, 12)
                        }.font(.system(size: 14))
                    }
                    if let executable = item.executable { field("Target program · " + item.status.title, executable) }
                    else { field("Target program", "No program path could be checked") }
                    field("Configuration", item.path)
                    Button("Show configuration in Finder") { reveal(item.path) }.font(.system(size: 13))
                    if item.status.needsReview { Text("An unavailable target can be on a disconnected disk. Check its location before deciding it is no longer needed.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary) }
                    if item.scope == .sharedAgents { Text("Pausing a shared helper here changes your account’s startup setting. Other accounts keep their own settings.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary) }
                }.padding(26).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack(spacing: 12) {
                if supported {
                    if let checked {
                        Button("Check again", action: check).disabled(!enabled)
                        Spacer(minLength: 8)
                        if checked.loaded || checked.startupAllowed { Button("Pause…") { prepare(.pause) }.disabled(!enabled) }
                        if !checked.loaded || !checked.startupAllowed { Button("Resume…") { prepare(.resume) }.buttonStyle(EbbButtonStyle(tone: .primary)).disabled(!enabled) }
                    } else { Text("Your account · reviewed changes").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary); Spacer(minLength: 8); Button("Check current status", action: check).disabled(!enabled) }
                } else { Text("Configuration kept · manage outside this screen").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary); Spacer() }
            }.padding(.horizontal, 22).frame(height: 76)
        }
    }
    private func field(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
            Text(value).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
