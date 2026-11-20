import SwiftUI

struct RemovedAppIdentityPopover: View {
    let entry: RemovedAppEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Earlier app observation").font(.system(size: 18, weight: .semibold))
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.application.name).font(.system(size: 16, weight: .semibold)).textSelection(.enabled)
                        Text(entry.application.bundleId).font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).textSelection(.enabled)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Earlier location").font(.system(size: 13, weight: .semibold)).foregroundStyle(EbbTheme.secondary)
                        Text(entry.application.path).font(.system(size: 14)).textSelection(.enabled)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("First noticed").font(.system(size: 13, weight: .semibold)).foregroundStyle(EbbTheme.secondary)
                        Text(entry.detected, style: .date).font(.system(size: 14)) + Text(" · ") + Text(entry.detected, style: .time)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 14)
            }
            Divider()
            Text("Not in the checked locations; the app may have moved elsewhere. Its current files are checked separately before removal.")
                .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(22).frame(width: 420, height: 350).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
            .modifier(PopoverInitialFocusReset())
    }
}
