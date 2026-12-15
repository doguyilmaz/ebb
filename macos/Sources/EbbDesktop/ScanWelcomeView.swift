import SwiftUI

struct ScanWelcomeView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState

    init(store: EbbStore) { self.store = store; live = store.liveScan }

    private var openingResults: Bool { store.status?.last != nil }

    private var actionTitle: String {
        if openingResults { return "Finishing…" }
        if live.command == .stopping { return "Stopping…" }
        if live.command.isPending { return "Starting…" }
        return store.scanRunning ? "Stop scan" : "Start scan"
    }

    private var feedback: String? {
        if store.statusUnavailable { return "Scan status unavailable" }
        if openingResults { return "Preparing your results…" }
        if let activity = live.activityTitle(isRunning: store.scanRunning) { return activity }
        if let notice = live.notice { return notice.summary }
        if locationNeedsChoice { return "Choose this location again." }
        return live.stopped ? "Scan stopped" : nil
    }

    private var location: String {
        if let completed = store.status?.last { return completed.root }
        if case .starting(_, let root) = live.command { return root }
        if store.scanRunning, let root = store.status?.scan.root { return root }
        if let path = live.notice?.unavailableLocation { return path }
        return live.firstScanLocation?.path ?? store.status?.defaultRoot ?? "/System/Volumes/Data"
    }

    private var locationNeedsChoice: Bool {
        if case .unverified = live.firstScanLocation { return true }
        return live.notice?.needsLocationChoice == true
    }

    var body: some View {
        HStack(spacing: 72) {
            VStack(alignment: .leading, spacing: 0) {
                Text("See where\nspace goes.")
                    .font(.system(size: 60, weight: .medium))
                    .tracking(-2.8)
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Find what’s taking up room on your Mac. Scan a disk or start with a folder you know.")
                    .font(.system(size: 17)).foregroundStyle(EbbTheme.secondary)
                    .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 352, alignment: .leading)
                    .padding(.top, 16)

                scope.padding(.top, 28)

                HStack(spacing: 15) {
                    scanButton
                    if let feedback {
                        VStack(alignment: .leading, spacing: 5) {
                            if !store.statusUnavailable && (store.scanRunning || live.command.isPending || openingResults) {
                                ScanMeter(progress: openingResults ? .init(phase: "analyzing") : live.progress,
                                          stopping: live.command == .stopping || openingResults)
                                    .frame(height: 6).help("Estimated scan progress").accessibilityHidden(true)
                            }
                            Text(feedback).font(EbbTheme.caption).monospacedDigit().lineLimit(1)
                                .foregroundStyle(live.notice == nil && !locationNeedsChoice ? EbbTheme.secondary : EbbTheme.orange)
                                .help(live.notice?.detail ?? feedback)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.frame(height: 40).padding(.top, 19)

                Label {
                    Text("Scanning never removes files.")
                } icon: {
                    Image(systemName: "lock.shield").accessibilityHidden(true)
                }
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .padding(.top, 14)
            }
            .frame(maxWidth: 432, alignment: .leading)

            let active = !store.statusUnavailable && (store.scanRunning || live.command.isPending || openingResults)
                && store.engineCapabilities.contains("live-folders-v1")
            ScanWelcomeGuide()
                .opacity(active ? 0 : 1).accessibilityHidden(active)
                .overlay {
                    if active {
                        Group {
                            if store.canPreviewScan, !openingResults, let client = store.client {
                                LiveFoldersView(client: client, root: location)
                                    .id(ObjectIdentifier(client)).id(location)
                            } else {
                                VStack(spacing: 22) {
                                    Image(nsImage: EbbBrandMark.image(size: 156, bands: true, monochrome: false))
                                        .frame(width: 156, height: 156).accessibilityHidden(true)
                                    Text(feedback ?? "Preparing your results…").font(EbbTheme.heading)
                                }
                            }
                        }
                        .padding(22).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .modifier(StorageWorkspacePanel())
                    }
                }
        }
        .padding(.horizontal, 48)
        .frame(maxWidth: 1032)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var scope: some View {
        VStack(spacing: 0) {
            WorkspaceDivider()
            HStack(spacing: 16) {
                Image(systemName: DiskFormat.locationName(location) == "This Mac" ? "internaldrive" : "folder")
                    .font(.system(size: 20, weight: .medium)).foregroundStyle(EbbTheme.tide)
                    .frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Scan location").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    Text(DiskFormat.locationName(location)).font(EbbTheme.heading)
                        .lineLimit(1).truncationMode(.middle).help(location)
                    if DiskFormat.locationName(location) != "This Mac" {
                        Text(location).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                            .lineLimit(1).truncationMode(.middle).help(location)
                    }
                }.accessibilityElement(children: .combine).frame(maxWidth: .infinity, alignment: .leading)
                Button("Choose a location…") { store.showStoragePicker = true }
                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                    .fixedSize().disabled(openingResults || store.client == nil || store.working)
            }
            .frame(height: 75)
            WorkspaceDivider()
        }
    }

    private var scanButton: some View {
        Button {
            Task {
                if store.scanRunning { await store.stopScan() }
                else { await store.scanCurrentLocation() }
            }
        } label: {
            Text(actionTitle).frame(width: 108)
        }.buttonStyle(.borderedProminent).controlSize(.large)
            .tint(store.scanRunning ? EbbTheme.warningFill : EbbTheme.tideFill)
            .disabled(openingResults || store.client == nil || live.command.isPending || store.busyAction != nil ||
                (!store.scanRunning && (store.working || locationNeedsChoice)))
    }
}
