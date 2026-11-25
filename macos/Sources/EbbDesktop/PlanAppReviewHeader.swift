import EbbCore
import SwiftUI

struct PlanAppReviewHeader: View {
    let scope: AppReviewScope
    let applicationItem: PlanItem?
    let unavailable: Bool
    let focus: FocusState<Bool>.Binding
    let openOutside: () -> Void

    private var outcome: String {
        if scope.applicationMissing { return "Review files left behind" }
        guard let applicationItem, applicationItem.blocked == nil else { return "The app stays installed" }
        return applicationItem.action.kind == "trash" ? "The app moves to Trash" : "Review the app and its data"
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(outcome).fontWeight(.medium).lineLimit(1)
                HStack(spacing: 9) {
                    Text(scope.name).lineLimit(1).truncationMode(.middle)
                        .help(scope.path).accessibilityHint(scope.path)
                    if !scope.complete {
                        Label("Partial check", systemImage: "exclamationmark.circle")
                            .foregroundStyle(EbbTheme.warning).fixedSize()
                    }
                }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
            if !scope.outside.isEmpty {
                Button(action: openOutside) {
                    HStack(spacing: 7) {
                        Text("\(scope.outside.count.formatted()) outside this review")
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                            .accessibilityHidden(true)
                    }.padding(.horizontal, 8).frame(height: 28)
                }
                .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, focused: focus.wrappedValue))
                .foregroundStyle(EbbTheme.tide).font(EbbTheme.caption.weight(.medium)).fixedSize()
                .focused(focus).modifier(QuietFocusStyle()).disabled(unavailable)
                .accessibilityHint("Show the recorded locations and why they are outside this review.")
            }
        }
    }
}
