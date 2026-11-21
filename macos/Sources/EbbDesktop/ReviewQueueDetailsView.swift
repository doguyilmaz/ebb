import SwiftUI

struct ReviewQueueDetailsView: View {
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Review details").font(EbbTheme.heading)
            WorkspaceScrollView {
                Text(message).font(.system(size: 13)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(18).frame(width: 390, height: 220)
            .foregroundStyle(EbbTheme.ink).background(EbbTheme.panel)
            .modifier(PopoverInitialFocusReset())
    }
}
