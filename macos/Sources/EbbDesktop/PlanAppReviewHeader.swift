import EbbCore
import SwiftUI

enum PlanAppReviewPage: Hashable {
    case items, outside
}

struct PlanAppReviewHeader: View {
    let scope: AppReviewScope
    let applicationItem: PlanItem?
    let itemCount: Int
    let page: PlanAppReviewPage
    let unavailable: Bool
    let focus: FocusState<PlanAppReviewPage?>.Binding
    let select: (PlanAppReviewPage) -> Void

    private var outcome: String {
        if scope.applicationMissing { return "Review files left behind" }
        guard let applicationItem, applicationItem.blocked == nil else { return "The app stays installed" }
        return applicationItem.action.kind == "trash" ? "The app moves to Trash" : "Review the app and its data"
    }

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(outcome).fontWeight(.medium).lineLimit(1)
                HStack(spacing: 9) {
                    Text(scope.name).lineLimit(1).truncationMode(.middle)
                        .help(scope.path).accessibilityHint(scope.path)
                    if !scope.complete {
                        Label("Partial check", systemImage: "exclamationmark.circle")
                            .foregroundStyle(EbbTheme.warning).fixedSize()
                            .help("Some related locations could not be checked.")
                    }
                }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
            if !scope.outside.isEmpty {
                HStack(spacing: 4) {
                    pageButton(.items, title: "Review items", count: itemCount)
                    pageButton(.outside, title: "Outside this review", count: scope.outside.count)
                }.padding(3)
                    .background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 9))
                    .disabled(unavailable)
            }
        }
    }

    @ViewBuilder private func pageButton(_ target: PlanAppReviewPage, title: String, count: Int) -> some View {
        let selected = page == target
        let button = Button { select(target) } label: {
            HStack(spacing: 7) {
                Text(title)
                Text(count.formatted()).monospacedDigit()
                    .foregroundStyle(selected ? EbbTheme.tide : EbbTheme.secondary)
            }.font(EbbTheme.caption.weight(.semibold))
                .foregroundStyle(selected ? EbbTheme.ink : EbbTheme.secondary)
                .padding(.horizontal, 9).frame(height: 28)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, selected: selected, showsBorder: true,
                                         focused: focus.wrappedValue == target))
        .focused(focus, equals: target).modifier(QuietFocusStyle()).fixedSize()
        .accessibilityLabel("\(title), \(count.formatted()) \(count == 1 ? "location" : "locations")")
        .accessibilityValue(selected ? "Selected" : "")
        .accessibilityIdentifier(target == .items ? "review.apps.items" : "review.apps.outside")
        if target == .items && page == .outside {
            button.keyboardShortcut(.cancelAction).help("Review items · Esc")
        } else if target == .outside {
            button.keyboardShortcut("2", modifiers: .command).help("Outside this review · ⌘2")
        } else {
            button
        }
    }
}
