import EbbCore
import SwiftUI

struct FindingImpactSummary: View {
    let finding: FindingView
    var expanded = false
    var showProtectedLocations: (() -> Void)?
    var showReviewLocations: (() -> Void)?

    var body: some View {
        let removal = FindingRemovalPresentation(finding: finding)
        VStack(alignment: .leading, spacing: 6) {
            if finding.ignored {
                heading("Ignored in cleanup", symbol: "eye.slash")
                Text("This item stays in place. Stop ignoring it to include it in cleanup again.")
                    .foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
            } else if finding.isKept {
                heading("Kept in place", symbol: CleanupProtection.symbol)
            } else {
                heading(removal.title, symbol: removal.symbol, warning: removal.permanent)
            }
            if finding.keptLocations > 0 {
                let count = finding.keptLocations
                let message = "\(count.formatted()) protected \(count == 1 ? "location stays" : "locations stay") in place."
                HStack(alignment: .top, spacing: 16) {
                    if let candidates = finding.partiallyProtectedReviewCount {
                        let title = FindingLocationsScope.forReview.locationCount(candidates)
                        locationLink(title, label: "Show " + title, action: showReviewLocations)
                    }
                    locationLink(message, label: "Show " + FindingLocationsScope.protected.locationCount(count),
                                 action: showProtectedLocations)
                }
            }
            if !finding.isKept && (!finding.ignored || expanded) {
                if finding.ignored {
                    Text("Suggested when included").font(EbbTheme.caption.weight(.semibold)).foregroundStyle(EbbTheme.secondary)
                        .padding(.top, 6)
                    heading(removal.title, symbol: removal.symbol)
                }
                if !finding.impact.isEmpty {
                    Text(finding.impact).foregroundStyle(EbbTheme.secondary)
                        .lineLimit(expanded ? nil : 2).fixedSize(horizontal: false, vertical: true)
                }
                if let action = finding.actions.first {
                    if action.kind == "command", action.fallback != nil {
                        Text(expanded ? "The review checks the tool and shows any fallback before you confirm." : "Review shows the tool and any fallback.")
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if expanded, let hint = action.hint, !hint.isEmpty {
                        Text(hint).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }.font(.system(size: 14)).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func heading(_ title: String, symbol: String, warning: Bool = false) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).frame(width: 16, height: 18, alignment: .leading).accessibilityHidden(true)
            Text(title)
        }.font(EbbTheme.heading).foregroundStyle(warning ? EbbTheme.orange : EbbTheme.ink)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func locationLink(_ title: String, label: String, action: (() -> Void)?) -> some View {
        if let action {
            Button(action: action) {
                HStack(spacing: 6) {
                    Text(title).fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                }
            }.buttonStyle(.borderless).font(.system(size: 13)).foregroundStyle(EbbTheme.tide).accessibilityLabel(label)
        } else {
            Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
