import SwiftUI

struct StoragePickerPanel: View {
    let phase: StoragePickerPhase
    @Binding var selectedID: String?
    let checking: Bool
    var refreshing = false
    var selectionReady = true
    var unmountedVolumes: Set<String> = []
    var unavailableIDs: Set<String> = []
    let actionMessage: String?
    let busy: Bool
    let refresh: () -> Void
    let cancel: () -> Void
    let chooseFolder: () -> Void
    var chooseSyncedFolder: (() -> Void)? = nil
    let scan: () -> Void
    @State var showingDetails = false

    private var selected: StoragePickerSource? { phase.sources.first { $0.id == selectedID } }
    private var selectedAvailability: StoragePickerAvailability { selected.map(availability) ?? .listed }

    private var status: String {
        if checking { return "Checking this location…" }
        if refreshing { return "Refreshing locations…" }
        if selectedAvailability == .disconnected { return "Disk disconnected. Reconnect it or choose another location." }
        if let actionMessage { return actionMessage }
        if selectedAvailability == .unavailable { return "Location unavailable. Refresh when it’s available again." }
        return phase.status
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Choose a scan location").font(EbbTheme.title)
                    Text("This Mac, connected disks, and cloud folders.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                }
                Spacer()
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
                if selectedAvailability == .unavailable && !showingDetails {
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
            .onChange(of: phase.hasDetails) { available in
                if !available { showingDetails = false }
            }
    }

    private var locations: some View {
        HStack(alignment: .top, spacing: 24) {
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if let catalog = phase.catalog {
                        if !catalog.disks.isEmpty {
                            groupTitle("Disks")
                            ForEach(catalog.disks) { disk in row(.disk(disk)) }
                        }
                        if !catalog.folders.isEmpty {
                            groupTitle("Cloud folder locations").padding(.top, catalog.disks.isEmpty ? 0 : 14)
                            ForEach(catalog.folders, id: \.path) { folder in row(.folder(folder)) }
                        }
                        if catalog.disks.isEmpty && catalog.folders.isEmpty { placeholder("No locations reported", symbol: "folder") }
                    } else if case .loading = phase {
                        placeholder("Reading locations…", symbol: "externaldrive")
                    } else {
                        placeholder("Locations unavailable", symbol: "externaldrive.badge.exclamationmark")
                    }
                }.padding(.trailing, 6).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(width: 308)
            Rectangle().fill(EbbTheme.line).frame(width: 1)
            StoragePickerDetail(source: selected, availability: selectedAvailability)
        }
    }

    private func groupTitle(_ title: String) -> some View {
        Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 12).frame(height: 22)
    }

    private func row(_ source: StoragePickerSource) -> some View {
        StoragePickerRow(source: source, selected: selectedID == source.id, availability: availability(source)) { selectedID = source.id }.disabled(refreshing)
    }

    private func availability(_ source: StoragePickerSource) -> StoragePickerAvailability {
        source.availability(unmountedVolumes: unmountedVolumes, unavailableIDs: unavailableIDs)
    }

    private func placeholder(_ title: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(EbbTheme.secondary)
            Text(title).font(.system(size: 14, weight: .medium))
            Text("You can still choose a folder yourself.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
    }
}
