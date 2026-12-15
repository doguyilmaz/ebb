import AppKit
import EbbCore
import SwiftUI

struct ApplicationIdentityDetails: View {
    let observation: ApplicationIdentityObservation
    private var app: ApplicationMetadata { observation.app }
    private var signature: ApplicationSignature? { observation.signature }
    @State private var section: ApplicationIdentitySection
    private let architectureState: ApplicationArchitectureState?
    private let loadsArchitectures: Bool
    private let isDemo: Bool

    init(observation: ApplicationIdentityObservation, section: ApplicationIdentitySection = .details,
         architectureState: ApplicationArchitectureState? = nil, loadsArchitectures: Bool = true, isDemo: Bool = false) {
        self.observation = observation; _section = State(initialValue: section)
        self.architectureState = architectureState; self.loadsArchitectures = loadsArchitectures
        self.isDemo = isDemo
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("App details").font(EbbTheme.heading)
                Spacer(minLength: 8)
                if observation.isPrevious { Label("Earlier check", systemImage: "clock").font(.system(size: 13)).foregroundStyle(EbbTheme.orange) }
            }
            Picker("App details section", selection: $section) {
                ForEach(ApplicationIdentitySection.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: section == .components ? 12 : 18) {
                    appHeading
                    switch section {
                    case .details: details
                    case .groups: groups
                    case .components: ApplicationComponentDetails(observation: observation)
                    case .architectures: ApplicationArchitectureDetails(app: app, previous: observation.isPrevious, state: architectureState ?? .init(), loads: loadsArchitectures)
                    }
                }.font(.system(size: 14)).frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 14)
            }
            Text(footer)
                .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                .frame(height: 34, alignment: .topLeading)
        }.padding(22).frame(width: 450, height: 390).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
    }
    @ViewBuilder private var appHeading: some View {
        let name = Text(app.name).font(.system(size: 15, weight: .medium)).truncationMode(.middle).help(app.name)
        if section == .components {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                name.lineLimit(1).layoutPriority(1)
                Spacer(minLength: 0)
                version
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                name.lineLimit(2)
                version
            }
        }
    }

    @ViewBuilder private var version: some View {
        if let version = app.version {
            Text("Version " + version).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .lineLimit(1).truncationMode(.middle).help(version).textSelection(.enabled)
        }
    }

    private var footer: String {
        switch section {
        case .architectures: "Main executable only. Helpers, plug-ins and macOS can add other requirements."
        case .groups: observation.isPrevious ? "Earlier check. Group files stay kept; other apps may share them." : "Group files stay kept because other apps can share them."
        case .components: "Declared inside the app bundle. Registration and ownership of other files aren’t checked here."
        case .details: observation.isPrevious ? "Earlier check. Metadata only; integrity and notarization aren’t verified." : "Signing metadata only. App integrity and notarization aren’t verified."
        }
    }
    @ViewBuilder private var details: some View {
        if !observation.otherInstallations.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Other installations").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                Text("These locations share this app’s bundle identifier.")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                AppOtherInstallationsList(installations: observation.otherInstallations)
            }
            Divider()
        }
        if let shortcut = observation.steamShortcut {
            VStack(alignment: .leading, spacing: 9) {
                Label("Steam shortcut", systemImage: "gamecontroller").font(EbbTheme.heading)
                Text("The size in Apps covers the shortcut bundle. Manage the game and its saves in Steam.")
                    .foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                field("Steam app ID", shortcut.appId)
                if let gamePath = shortcut.gamePath {
                    field("Game folder", gamePath)
                    if !isDemo, !observation.isPrevious, let url = Self.gameFolder(shortcut) {
                        Button("Show game folder in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                    }
                }
                else if shortcut.manifestPath != nil {
                    Text("The manifest matched. Its game folder couldn’t be verified.").foregroundStyle(EbbTheme.secondary)
                }
                if let manifestPath = shortcut.manifestPath { field("Matching manifest", manifestPath) }
                if let note = steamLibraryNote(shortcut) {
                    Text(note).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Divider()
        }
        AppInstallerReceiptDetails(app: app, previous: observation.isPrevious, isDemo: isDemo)
            .id(ApplicationArchitectureReadKey(app, previous: observation.isPrevious))
        Divider()
        VStack(alignment: .leading, spacing: 10) {
            Text("Signing information").font(EbbTheme.heading)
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
            } else { Text(observation.wasChecked ? "Signing details weren’t available for this check." : "Check this app’s files to read its signing details.").foregroundStyle(EbbTheme.secondary) }
        }
        Divider()
        field("Bundle ID", app.bundleId)
        field("Location", app.path)
    }

    static func gameFolder(_ shortcut: ApplicationSteamShortcut) -> URL? {
        guard shortcut.libraryCheck == "checked", let path = shortcut.gamePath, let manifest = shortcut.manifestPath,
              let id = UInt32(shortcut.appId), id > 0, String(id) == shortcut.appId,
              path.hasPrefix("/"), !path.utf8.contains(0), !path.contains("//"),
              !path.split(separator: "/").contains(where: { $0 == ".." || $0 == "." }) else { return nil }
        let game = URL(fileURLWithPath: path, isDirectory: true)
        let common = game.deletingLastPathComponent()
        let library = common.deletingLastPathComponent()
        guard common.lastPathComponent == "common", library.lastPathComponent == "steamapps",
              FilePathKey.matches(manifest, library.appendingPathComponent("appmanifest_\(id).acf", isDirectory: false).path)
        else { return nil }
        return game
    }

    private func steamLibraryNote(_ shortcut: ApplicationSteamShortcut) -> String? {
        switch shortcut.libraryCheck {
        case "multiple": "Multiple Steam libraries match this app ID. Check Storage in Steam for the active installation."
        case "partial": "Some Steam libraries couldn’t be verified."
        case "checked" where shortcut.manifestPath == nil: "No installation was verified for this Steam app ID."
        case nil where shortcut.manifestPath == nil: "No matching manifest was verified in the default Steam library."
        default: nil
        }
    }

    @ViewBuilder private var groups: some View {
        if let signature, signature.state == "recorded" {
            Text("\(signature.groups.count) reported app group\(signature.groups.count == 1 ? "" : "s")").font(EbbTheme.heading)
            if !signature.complete { Text("Some group details couldn’t be read.").foregroundStyle(EbbTheme.secondary) }
            ForEach(Array(signature.groups.enumerated()), id: \.offset) { _, group in Text(group).textSelection(.enabled) }
        } else { Text(!observation.wasChecked ? "Check this app’s files to read its shared groups." : "No shared-group details available in this check").foregroundStyle(EbbTheme.secondary) }
    }
    private func field(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
            Text(value).font(.system(size: 14)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }
}
