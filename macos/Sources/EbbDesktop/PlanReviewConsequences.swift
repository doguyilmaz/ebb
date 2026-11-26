import SwiftUI

struct PlanReviewConsequences: View {
    let effects: [PlanActionSummary.RecoveryEffect]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 16, alignment: .leading),
                            GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 4) {
            ForEach(effects, id: \.message) { effect in
                HStack(spacing: 7) {
                    Image(systemName: effect.symbol)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(effect.caution ? EbbTheme.warning : EbbTheme.tide)
                        .frame(width: 16, height: 16)
                        .accessibilityHidden(true)
                    Text(effect.message).foregroundStyle(EbbTheme.ink)
                }
            }
        }
    }
}
