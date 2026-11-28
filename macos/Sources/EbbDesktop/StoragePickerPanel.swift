import AppKit
import EbbCore
import SwiftUI

struct StoragePickerPanel: View {
    let phase: StoragePickerPhase
    @Binding var selectedID: String?
    let checking: Bool
    var refreshing = false
    var selectionReady = true
    var unmountedVolumes: Set<String> = []
    var unavailableLocations: [String: StoragePickerAvailability] = [:]
    var missingSelection: StoragePickerSource?
    let actionMessage: String?
    let busy: Bool
    let refresh: () -> Void
    let cancel: () -> Void
    let chooseFolder: () -> Void
    var chooseSyncedFolder: (() -> Void)? = nil
    let scan: () -> Void
    var recovery: StoragePickerRecovery? = nil
    @State var showingDetails = false
    var scopeSelection: Binding<StoragePickerScope> = .constant(.all)
    @StateObject private var input = WindowKeyboardInput.State()

    private var scope: StoragePickerScope { scopeSelection.wrappedValue }

    private var selected: StoragePickerSource? {
        if let missingSelection, missingSelection.id == selectedID, scope.includes(missingSelection) { return missingSelection }
        return phase.sources.first { $0.id == selectedID && scope.includes($0) }
    }
    private var selectedAvailability: StoragePickerAvailability { selected.map(availability) ?? .listed }

    private var status: String {
        if checking { return "Checking this location…" }
        if refreshing { return "Refreshing locations…" }
        if selectedAvailability == .disconnected { return "Disk disconnected. Reconnect it or choose another location." }
        if let actionMessage { return actionMessage }
        if selectedAvailability == .unavailable { return "Location unavailable. Refresh when it’s available again." }
        if selectedAvailability.offersRefresh { return "Scanning is paused for this location." }
        return phase.status
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Choose a scan location").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                    Text("This Mac, connected disks, and cloud folders.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                }
                Spacer()
                if recovery != nil, selected != nil, !showingDetails {
                    Button("Saved scan") { selectedID = nil }
                        .buttonStyle(EbbButtonStyle(tone: .quiet))
                        .accessibilityIdentifier("storage.picker.saved-origin")
                        .help("Return to the original scan location and its connection status.")
                }
                Button(action: refresh) { Image(systemName: "arrow.clockwise").frame(width: 20, height: 20) }
                    .help("Refresh locations").accessibilityLabel("Refresh locations").disabled(checking || refreshing)
            }.frame(height: 52, alignment: .top)
            ZStack(alignment: .topLeading) {
                locations
                    .opacity(showingDetails ? 0 : 1)
                    .disabled(showingDetails)
                    .allowsHitTesting(!showingDetails)
                    .accessibilityHidden(showingDetails)
                if showingDetails { StorageDiscoveryDetails(phase: phase) }
            }.frame(height: 300)
            Divider()
            HStack(alignment: .center, spacing: 8) {
                Text(status)
                    .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if selectedAvailability.offersRefresh && !showingDetails {
                    Button("Refresh locations", action: refresh).disabled(refreshing)
                }
                if phase.hasDetails && !showingDetails {
                    Button("Details") { showingDetails = true }
                }
            }.frame(height: 34)
            HStack(spacing: 10) {
                Button("Choose folder…", action: chooseFolder).disabled(busy)
                if let chooseSyncedFolder {
                    Button("Choose synced folder…", action: chooseSyncedFolder).disabled(busy)
                        .help("Scan a custom sync location and save a rule that keeps its files out of cleanup.")
                        .accessibilityHint("Saves a cleanup protection rule before scanning the folder you choose.")
                }
                Spacer()
                Button(showingDetails ? "Back to locations" : "Cancel") {
                    if showingDetails { showingDetails = false } else { cancel() }
                }.keyboardShortcut(.cancelAction)
                Button(checking ? "Checking…" : "Scan location", action: scan)
                    .buttonStyle(EbbButtonStyle(tone: .primary)).keyboardShortcut(.defaultAction)
                    .disabled(showingDetails || checking || refreshing || busy || selectedAvailability != .listed || !phase.canVerifySelection || !selectionReady || selected?.canScan != true)
                    .frame(width: 126)
            }.frame(height: 32)
        }.padding(24).frame(width: 740, height: 548)
            .font(EbbTheme.body).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).buttonStyle(EbbButtonStyle())
            .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
            .onAppear {
                input.forwardingWindow = NSApp?.keyWindow?.sheetParent ?? NSApp?.keyWindow
            }
            .onChange(of: phase.hasDetails) { available in
                if !available { showingDetails = false }
            }
    }

    private var locations: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 10) {
                EbbSegmentedControl(label: "Scan location type", selection: scopeSelection, options: StoragePickerScope.allCases,
                                    compact: true, showsFocus: input.usesKeyboard) { $0.rawValue }
                WorkspaceScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        if let catalog = phase.catalog {
                            listedLocations(catalog)
                        } else if case .loading = phase {
                            placeholder("Reading locations…", symbol: "externaldrive")
                        } else {
                            placeholder("Locations unavailable", symbol: "externaldrive.badge.exclamationmark")
                        }
                    }.padding(.trailing, 6).frame(maxWidth: .infinity, alignment: .leading)
                }.id(scope)
            }.frame(width: 308)
            Rectangle().fill(EbbTheme.line).frame(width: 1)
            if selected == nil, let recovery {
                recovery
            } else {
                StoragePickerDetail(source: selected, availability: selectedAvailability)
            }
        }
    }

    @ViewBuilder private func listedLocations(_ catalog: StorageLocationCatalog) -> some View {
        let disks = scope == .cloud ? [] : catalog.disks
        let folders = scope == .disks ? [] : catalog.folders
        if !disks.isEmpty {
            if scope == .all { groupTitle("Disks") }
            ForEach(disks) { disk in row(.disk(disk)) }
        }
        if !folders.isEmpty {
            if scope == .all { groupTitle("Cloud folder locations").padding(.top, disks.isEmpty ? 0 : 14) }
            ForEach(folders, id: \.path) { folder in row(.folder(folder)) }
        }
        if disks.isEmpty && folders.isEmpty {
            switch scope {
            case .all: placeholder("No locations reported", symbol: "folder")
            case .disks: placeholder("No disks reported", symbol: "externaldrive")
            case .cloud:
                placeholder("No cloud folders found", symbol: "icloud",
                            detail: chooseSyncedFolder == nil ? "You can still choose a local folder."
                                : "Use Choose synced folder for a custom location with cleanup protection.")
            }
        }
    }

    private func groupTitle(_ title: String) -> some View {
        Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 12).frame(height: 22)
    }

    private func row(_ source: StoragePickerSource) -> some View {
        StoragePickerRow(source: source, selected: selectedID == source.id, availability: availability(source),
                         showsKeyboardFocus: input.usesKeyboard) { selectedID = source.id }.disabled(refreshing)
    }

    private func availability(_ source: StoragePickerSource) -> StoragePickerAvailability {
        if missingSelection?.id == source.id { return .missing }
        return source.availability(unmountedVolumes: unmountedVolumes, unavailableLocations: unavailableLocations)
    }

    private func placeholder(_ title: String, symbol: String, detail: String = "You can still choose a folder yourself.") -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(EbbTheme.secondary)
            Text(title).font(.system(size: 14, weight: .medium))
            Text(detail).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
    }
}
