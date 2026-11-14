import EbbCore
import SwiftUI

struct PlanItemDetails: View {
    let item: PlanItem
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.title ?? URL(fileURLWithPath: item.path).lastPathComponent).font(.system(size: 15, weight: .semibold))
            Text(item.path).font(.system(size: 14)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            EbbBadge(text: item.safety)
        }.padding(20).frame(width: 420).foregroundStyle(EbbTheme.ink)
    }
}
