import EbbCore
import SwiftUI

struct PlanItemDetails: View {
    let item: PlanItem
    var body: some View {
        let presentation = PlanItemPresentation(item: item)
        VStack(alignment: .leading, spacing: 12) {
            Text(item.appContext == nil ? item.title ?? presentation.title : presentation.title)
                .font(.system(size: 15, weight: .semibold)).lineLimit(2).help(item.title ?? presentation.title)
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(presentation.detailFields.enumerated()), id: \.offset) { _, field in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(field.0).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                            Text(field.1).font(.system(size: 14)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: min(270, CGFloat(presentation.detailFields.count) * 85))
            EbbBadge(text: item.safety)
        }.padding(20).frame(width: 420).foregroundStyle(EbbTheme.ink)
    }
}
