import EbbCore
import SwiftUI

struct FindingImpactSummary: View {
    let finding: FindingView

    var body: some View {
        let removal = FindingRemovalPresentation(finding: finding)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: removal.symbol).font(.system(size: 20))
                .foregroundStyle(removal.permanent ? EbbTheme.orange : EbbTheme.tide)
                .frame(width: 28, height: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(removal.title).font(.system(size: 15, weight: .semibold))
                Text(finding.impact).foregroundStyle(EbbTheme.secondary)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                if let action = finding.actions.first {
                    if action.kind == "command", action.fallback != nil {
                        Text("The review checks the tool and shows any fallback before you confirm.")
                            .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let hint = action.hint, !hint.isEmpty {
                        DisclosureGroup("Action details") {
                            Text(hint).font(.system(size: 13)).textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                        }
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.font(.system(size: 14))
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((removal.permanent ? EbbTheme.orange : EbbTheme.tide).opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
    }
}
