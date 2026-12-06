import EbbCore
import SwiftUI

struct DashboardScanHeader: View {
    let snapshot: Meta
    let showsSavedScan: Bool
    let canChooseLocation: Bool
    var chooseLocation: (() -> Void)?
    var retry: SavedLocationRetryButton? = nil
    var rescanRemountedLocation: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Text(showsSavedScan ? "Showing saved scan" : "Scan location")
                    .foregroundStyle(EbbTheme.secondary)
                if snapshot.hasLimitedCoverage && chooseLocation == nil && retry == nil {
                    Label("Limited coverage", systemImage: "exclamationmark.circle")
                        .foregroundStyle(EbbTheme.orange).lineLimit(1)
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
            }.font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                .accessibilityElement(children: .combine)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
