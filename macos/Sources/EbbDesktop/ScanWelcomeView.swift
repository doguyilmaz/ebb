import SwiftUI

struct ScanWelcomeView: View {
    private static let mark = EbbBrandMark.image(size: 254, bands: true, monochrome: false)

    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState

    init(store: EbbStore) { self.store = store; live = store.liveScan }

    private var actionTitle: String {
        if live.command == .stopping { return "Stopping…" }
        if live.command.isPending { return "Starting…" }
        return store.scanRunning ? "Stop scan" : "Start scan"
    }

    private var feedback: String? {
        if let activity = live.activityTitle(isRunning: store.scanRunning) { return activity }
        if let notice = live.notice { return notice.summary }
        return live.stopped ? "Scan stopped" : nil
    }

    private var location: String {
        if case .starting(_, let root) = live.command { return root }
        if store.scanRunning, let root = store.status?.scan.root { return root }
        return store.status?.defaultRoot ?? "/System/Volumes/Data"
    }

    var body: some View {
        HStack(spacing: 64) {
            VStack(alignment: .leading, spacing: 0) {
                Text("See where\nspace goes.")
                    .font(.system(size: 54, weight: .semibold))
                    .tracking(-2)
                    .accessibilityAddTraits(.isHeader)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Find large files and forgotten downloads. Review what to keep after the scan.")
                    .font(.system(size: 17)).foregroundStyle(EbbTheme.secondary)
                    .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 380, alignment: .leading)
                    .padding(.top, 14)

                scope.padding(.top, 28)

                HStack(spacing: 15) {
                    scanButton
                    if let feedback {
                        Text(feedback).font(EbbTheme.caption).monospacedDigit().lineLimit(1)
                            .foregroundStyle(live.notice == nil ? EbbTheme.secondary : EbbTheme.orange)
                            .help(feedback)
                    }
                }.frame(height: 36).padding(.top, 18)

                Label {
                    Text("Scanning never removes files.")
                } icon: {
                    Image(systemName: "eye").accessibilityHidden(true)
                }
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .padding(.top, 14)
            }
            .frame(maxWidth: 460, alignment: .leading)

            artwork
        }
        .padding(.horizontal, 48)
        .frame(maxWidth: 1000)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var scope: some View {
        VStack(spacing: 0) {
            WorkspaceDivider()
            HStack(spacing: 16) {
                Image(systemName: "internaldrive")
                    .font(.system(size: 20, weight: .medium)).foregroundStyle(EbbTheme.tide)
                    .frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Scan location").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    Text(DiskFormat.locationName(location)).font(EbbTheme.heading)
                        .lineLimit(1).truncationMode(.middle).help(location)
                }.accessibilityElement(children: .combine).frame(maxWidth: .infinity, alignment: .leading)
                Button("Choose a location…") { store.showStoragePicker = true }
                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                    .fixedSize().disabled(store.working)
            }
            .frame(height: 62)
            WorkspaceDivider()
        }
    }

    private var scanButton: some View {
        Button {
            Task {
                if store.scanRunning { await store.stopScan() }
                else { await store.scan(full: true) }
            }
        } label: {
            Text(actionTitle).frame(width: 98)
        }.buttonStyle(.borderedProminent).controlSize(.large)
            .tint(store.scanRunning ? EbbTheme.warningFill : EbbTheme.tideFill)
            .disabled(live.command.isPending || store.busyAction != nil || (!store.scanRunning && store.working))
    }

    private var artwork: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [EbbTheme.tide.opacity(0.10), EbbTheme.paper], center: .center,
                                        startRadius: 30, endRadius: 174))
            Circle().strokeBorder(EbbTheme.line.opacity(0.8), lineWidth: 1)
            Circle().strokeBorder(EbbTheme.line.opacity(0.55), lineWidth: 1).padding(17)
            Image(nsImage: Self.mark).frame(width: 254, height: 254)
        }
        .frame(width: 346, height: 346)
        .accessibilityHidden(true)
    }
}
