import EbbCore
import SwiftUI

struct FindingImpactSummary: View {
    let finding: FindingView
    var expanded = false
    var showProtectedLocations: (() -> Void)?

    var body: some View {
        let removal = FindingRemovalPresentation(finding: finding)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: finding.isKept ? CleanupProtection.symbol : removal.symbol)
                    .frame(width: 16, height: 18, alignment: .leading).accessibilityHidden(true)
                Text(finding.isKept ? "Kept in place" : removal.title)
            }
                .font(EbbTheme.heading)
                .foregroundStyle(!finding.isKept && removal.permanent ? EbbTheme.orange : EbbTheme.ink)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            if finding.keptLocations > 0 {
                let count = finding.keptLocations
                let message = "\(count.formatted()) protected \(count == 1 ? "location stays" : "locations stay") in place."
                if let showProtectedLocations {
                    Button(action: showProtectedLocations) {
                        HStack(spacing: 6) {
                            Text(message).fixedSize(horizontal: false, vertical: true)
                            Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                        }
                    }.buttonStyle(.borderless).font(.system(size: 13)).foregroundStyle(EbbTheme.tide)
                        .accessibilityLabel("Show \(count.formatted()) protected \(count == 1 ? "location" : "locations")")
                        .accessibilityHint("Open the locations kept by folder or sync protection")
                } else {
                    Text(message).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !finding.isKept, !finding.impact.isEmpty {
                Text(finding.impact).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(expanded ? nil : 2).fixedSize(horizontal: false, vertical: true)
            }
            if !finding.isKept, let action = finding.actions.first {
                if action.kind == "command", action.fallback != nil {
                    Text(expanded ? "The review checks the tool and shows any fallback before you confirm." : "Review shows the tool and any fallback.")
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if expanded, let hint = action.hint, !hint.isEmpty {
                    Text(hint).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }.font(.system(size: 14)).frame(maxWidth: .infinity, alignment: .leading)
    }
}
