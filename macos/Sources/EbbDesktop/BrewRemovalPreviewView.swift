import SwiftUI

struct BrewRemovalPreviewView: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Homebrew’s removal preview").font(.system(size: 17, weight: .semibold))
            Text("Checked again before removal. Package scripts can have additional effects.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
            WorkspaceScrollView {
                Text(text).font(.system(size: 13, design: .monospaced)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 14)
            }
        }.padding(22).frame(width: 540, height: 360).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
    }
}
