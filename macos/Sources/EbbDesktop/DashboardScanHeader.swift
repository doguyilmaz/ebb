import EbbCore
import SwiftUI

struct DashboardScanHeader: View {
    let snapshot: Meta
    let showsSavedScan: Bool
    let canChooseLocation: Bool
    var chooseLocation: (() -> Void)?
    var retry: SavedLocationRetryButton? = nil
    var rescanRemountedLocation: (() -> Void)? = nil
    var previous: Meta? = nil
    var mainChange: String? = nil
    var openChanges: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Text(showsSavedScan ? "Showing saved scan" : "Scan location")
                    .foregroundStyle(EbbTheme.secondary)
                if snapshot.hasLimitedCoverage && chooseLocation == nil && retry == nil {
                    let summary = ScanSummary(snapshot)
                    let explanation = summary.readIssues?.explanation ?? summary.onlineOnly?.explanation ?? ""
                    let label = Label("Limited coverage", systemImage: "exclamationmark.circle")
                    Group {
                        if let openChanges { Button(action: openChanges) { label }.buttonStyle(.borderless) } else { label }
                    }.foregroundStyle(EbbTheme.orange).lineLimit(1).fixedSize().help(explanation)
                }
                if let rescanRemountedLocation {
                    Button("Rescan this location", action: rescanRemountedLocation)
                        .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                        .fixedSize().disabled(!canChooseLocation)
                }
                if let chooseLocation {
                    Button("Choose a location…", action: chooseLocation)
                        .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                        .fixedSize().disabled(!canChooseLocation)
                }
                if let retry {
                    retry.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                        .fixedSize().disabled(!canChooseLocation)
                }
            }.font(.system(size: 13, weight: .medium)).frame(height: 19)
            Text(DiskFormat.locationName(snapshot.root)).font(EbbTheme.title)
                .lineLimit(1).truncationMode(.middle).help(snapshot.root)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                Text("\(DiskFormat.bytes(snapshot.scanned)) scanned")
                    .monospacedDigit().fixedSize()
                Circle().fill(EbbTheme.line).frame(width: 3, height: 3).accessibilityHidden(true)
                Text(DiskFormat.scanTime(snapshot.time)).lineLimit(1).help(DiskFormat.dateWithSeconds(snapshot.time))
                if let previous, let openChanges, previous.scanned != snapshot.scanned {
                    Circle().fill(EbbTheme.line).frame(width: 3, height: 3).accessibilityHidden(true)
                    sizeChange(since: previous, open: openChanges)
                }
            }.font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sizeChange(since previous: Meta, open: @escaping () -> Void) -> some View {
        let grew = snapshot.scanned > previous.scanned
        let amount = grew ? snapshot.scanned - previous.scanned : previous.scanned - snapshot.scanned
        let change = "\(DiskFormat.bytes(amount)) \(grew ? "more" : "less")"
        let compared = change + " than the previous scan"
        let place = mainChange.map { ", mostly in \($0)" }
        let symbol = grew ? "arrow.up.right" : "arrow.down.right"
        return Button(action: open) {
            Group {
                if #available(macOS 13.0, *) {
                    ViewThatFits(in: .horizontal) {
                        if let place {
                            Label(compared + place, systemImage: symbol).fixedSize()
                            Label(change + place, systemImage: symbol).fixedSize()
                        }
                        Label(compared, systemImage: symbol)
                    }
                } else {
                    Label(compared + (place ?? ""), systemImage: symbol)
                }
            }.monospacedDigit().lineLimit(1)
        }.buttonStyle(.borderless).foregroundStyle(grew ? EbbTheme.warning : EbbTheme.tide)
            .help("Compared with the scan from \(DiskFormat.dateWithSeconds(previous.time)). Open to see which folders changed.")
            .accessibilityIdentifier("storage.size-change")
    }
}
