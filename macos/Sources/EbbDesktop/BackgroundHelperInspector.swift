import EbbRuntime
import SwiftUI

struct BackgroundHelperInspector: View {
    let item: BackgroundItem
    let checked: BackgroundLaunchState?
    var conflictingConfiguration: String? = nil
    var earlierAppName: String? = nil
    var earlierAppEnabled = false
    var openEarlierApp: () -> Void = {}
    let enabled: Bool
    let reveal: (String) -> Void
    let check: () -> Void
    let prepare: (BackgroundControlAction) -> Void
    private var supported: Bool {
        let label = item.label.lowercased()
        return item.scope != .systemDaemons && item.status != .unreadable && item.executable != nil && label != "com.apple" && !label.hasPrefix("com.apple.") && label != "com.doguyilmaz.ebb" && !label.hasPrefix("com.doguyilmaz.ebb.")
    }
    private var referenceTitle: String {
        if item.hasAmbiguousAppAssociation { return "App references · multiple possible apps" }
        return item.referencesMultipleApps ? "References to several apps" : "App references · ownership unverified"
    }
    var body: some View {
        VStack(spacing: 0) {
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 14) {
                        if let path = item.applicationPath { InstalledAppIcon(path: path, name: item.title, size: 44) }
                        else { Image(systemName: "app.connected.to.app.below.fill").font(.system(size: 27)).foregroundStyle(EbbTheme.tide).frame(width: 44, height: 44) }
                        VStack(alignment: .leading, spacing: 7) {
                            Text(item.title).font(EbbTheme.title).lineLimit(2).truncationMode(.middle).help(item.title)
                            Text(item.label).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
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
                                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                            BackgroundHelperLocation(title: "Other plist with this label", path: conflictingConfiguration, symbol: "doc.on.doc", reveal: reveal)
                        } else if let checked {
                            HStack(alignment: .top, spacing: 20) {
                                field("This session", checked.loaded ? "Loaded by macOS" : "Not loaded")
                                field("At startup", checked.startupAllowed ? "Allowed" : "Paused")
                            }
                            Text("Loaded helpers may wait for an app or timer; loaded doesn’t mean running.")
                                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        } else {
                            Text(supported ? "Startup and session status haven’t been checked." : "Manage this helper through its app or Login Items settings.")
                                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        }
                    }
                    Divider()
                    if let earlierAppName {
                        HStack(spacing: 16) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Earlier app location").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                Text(earlierAppName).font(EbbTheme.heading).lineLimit(1).truncationMode(.middle).help(earlierAppName)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            Button("View in Left behind", action: openEarlierApp).disabled(!earlierAppEnabled)
                                .help("Check this exact configuration in the earlier app’s file review")
                        }.frame(height: 46)
                        Divider()
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        if let executable = item.executable {
                            BackgroundHelperLocation(title: "Program location", path: executable, symbol: "terminal", reveal: reveal)
                        } else { field("Program location", "No program path could be checked") }
                        BackgroundHelperLocation(title: "Configuration", path: item.path, symbol: "doc.text", reveal: reveal)
                    }
                    if !item.applicationReferences.isEmpty {
                        DisclosureGroup(referenceTitle) {
                            BackgroundReferenceDetails(references: item.applicationReferences).padding(.top, 12)
                        }.font(EbbTheme.body)
                    }
                    if item.status.needsReview { Text("An unavailable target can be on a disconnected disk. Check its location before deciding it is no longer needed.").font(EbbTheme.body).foregroundStyle(EbbTheme.secondary) }
                    if item.scope == .sharedAgents { Text("Pausing a shared helper here changes your account’s startup setting. Other accounts keep their own settings.").font(EbbTheme.body).foregroundStyle(EbbTheme.secondary) }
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
                            .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        Spacer(minLength: 8)
                        Button(conflictingConfiguration == nil ? "Check current status" : "Check again", action: check).disabled(!enabled)
                    }
                } else { Text("Configuration kept · manage outside this screen").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary); Spacer() }
            }.padding(.horizontal, 22).frame(height: 76)
        }
    }
    private func field(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            Text(value).font(EbbTheme.body.weight(.medium)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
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
