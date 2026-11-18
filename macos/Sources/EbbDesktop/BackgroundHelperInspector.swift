import EbbRuntime
import SwiftUI

struct BackgroundHelperInspector: View {
    let item: BackgroundItem
    let checked: BackgroundLaunchState?
    var conflictingConfiguration: String? = nil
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
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 14) {
                        if let path = item.applicationPath { InstalledAppIcon(path: path, name: item.title, size: 44) }
                        else { Image(systemName: "app.connected.to.app.below.fill").font(.system(size: 27)).foregroundStyle(EbbTheme.violet).frame(width: 44, height: 44) }
                        VStack(alignment: .leading, spacing: 7) {
                            Text(item.title).font(.system(size: 22, weight: .semibold)).lineLimit(2).truncationMode(.middle).help(item.title)
                            Text(item.label).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                                .lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(item.label)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .top, spacing: 20) {
                            field("Installed for", item.scope.title)
                            field("Program", programStatus)
                        }
                        if let conflictingConfiguration {
                            Text("Another plist declares this service label. Pause and Resume are unavailable.")
                                .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                            BackgroundHelperLocation(title: "Other plist with this label", path: conflictingConfiguration, symbol: "doc.on.doc", reveal: reveal)
                        } else if let checked {
                            HStack(alignment: .top, spacing: 20) {
                                field("This session", checked.loaded ? "Loaded by macOS" : "Not loaded")
                                field("At startup", checked.startupAllowed ? "Allowed" : "Paused")
                            }
                            Text("Loaded helpers may wait for an app or timer; loaded doesn’t mean running.")
                                .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        } else {
                            Text(supported ? "Startup and session status haven’t been checked." : "Manage this helper through its app or Login Items settings.")
                                .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        }
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 12) {
                        if let executable = item.executable {
                            BackgroundHelperLocation(title: "Program location", path: executable, symbol: "terminal", reveal: reveal)
                        } else { field("Program location", "No program path could be checked") }
                        BackgroundHelperLocation(title: "Configuration", path: item.path, symbol: "doc.text", reveal: reveal)
                    }
                    if !item.applicationReferences.isEmpty {
                        DisclosureGroup("App references · ownership unverified") {
                            BackgroundReferenceDetails(references: item.applicationReferences).padding(.top, 12)
                        }.font(.system(size: 14))
                    }
                    if item.status.needsReview { Text("An unavailable target can be on a disconnected disk. Check its location before deciding it is no longer needed.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary) }
                    if item.scope == .sharedAgents { Text("Pausing a shared helper here changes your account’s startup setting. Other accounts keep their own settings.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary) }
                }.padding(.horizontal, 24).padding(.vertical, 20).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack(spacing: 12) {
                if supported {
                    if let checked, conflictingConfiguration == nil {
                        Button("Check again", action: check).disabled(!enabled)
                        Spacer(minLength: 8)
                        if checked.loaded || checked.startupAllowed { Button("Pause…") { prepare(.pause) }.disabled(!enabled) }
                        if !checked.loaded || !checked.startupAllowed { Button("Resume…") { prepare(.resume) }.buttonStyle(EbbButtonStyle(tone: .primary)).disabled(!enabled) }
                    } else {
                        Text(conflictingConfiguration == nil ? "Your account · reviewed changes" : "Conflicting service label")
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        Spacer(minLength: 8)
                        Button(conflictingConfiguration == nil ? "Check current status" : "Check again", action: check).disabled(!enabled)
                    }
                } else { Text("Configuration kept · manage outside this screen").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary); Spacer() }
            }.padding(.horizontal, 22).frame(height: 76)
        }
    }
    private func field(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
            Text(value).font(.system(size: 14, weight: .medium)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var programStatus: String {
        switch item.status {
        case .targetFound: "File found"
        case .targetUnavailable: "File unavailable"
        case .unverified: "Not verified"
        case .unreadable: "Configuration unreadable"
        }
    }
}
