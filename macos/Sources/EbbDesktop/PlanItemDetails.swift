import EbbCore
import SwiftUI

struct PlanItemDetails: View {
    let item: PlanItem
    var body: some View {
        let presentation = PlanItemPresentation(item: item)
        let title = item.appContext == nil ? item.title ?? presentation.title : presentation.title
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 15, weight: .semibold)).lineLimit(2).help(title)
            // The hidden sizing copy keeps the initial layout content-sized on macOS 12 too.
            // Only the overlaid scroll content is visible, selectable and accessible.
            fields(presentation)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxHeight: 270, alignment: .top)
                .hidden()
                .overlay(alignment: .top) {
                    WorkspaceScrollView {
                        fields(presentation)
                    }
                }
            EbbBadge(text: item.safety)
        }.padding(20).frame(width: 420).foregroundStyle(EbbTheme.ink)
            .modifier(PopoverInitialFocusReset())
    }

    private func fields(_ presentation: PlanItemPresentation) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(presentation.detailFields.enumerated()), id: \.offset) { _, field in
                VStack(alignment: .leading, spacing: 4) {
                    Text(field.0).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                    Text(field.1).font(.system(size: 14)).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
