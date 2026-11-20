import SwiftUI

struct BrewPackageNotes: View {
    let text: String
    var title = "Package notes"
    var body: some View {
        WorkspaceScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(title).font(.system(size: 17, weight: .semibold))
                Text(text).font(.system(size: 14)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(20).padding(.trailing, 12)
        }.frame(width: 440, height: 280).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
            .modifier(PopoverInitialFocusReset())
    }
}
