import EbbCore
import SwiftUI

struct ConnectionAccessCard: View {
    let access: WebAccess?
    let connected: Bool
    let failed: Bool
    let busy: Bool
    let remove: (String) -> Void

    var body: some View {
        EbbCard(minimumHeight: 176) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "link").foregroundStyle(EbbTheme.violet).accessibilityHidden(true)
                    Text("Web access").font(EbbTheme.strong(15))
                    Spacer()
                    Text(access.map { "\($0.allowed.count) allowed" } ?? "—").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                }
                Text("Pages allowed to connect to the engine on this Mac.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    .frame(height: 32, alignment: .topLeading)
            }
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let access {
                        if access.allowed.isEmpty { Text("No pages are allowed.").foregroundStyle(EbbTheme.secondary) }
                        ForEach(access.allowed, id: \.self) { origin in
                            HStack(spacing: 8) {
                                Text(origin).font(.system(size: 13)).lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(origin)
                                if access.paired.contains(origin) { EbbBadge(text: "Paired") }
                                Spacer(minLength: 0)
                                Button("Remove") { remove(origin) }.disabled(busy).fixedSize()
                            }
                        }
                    } else {
                        Text(!connected ? "Connect to read allowed pages." : failed ? "Web access couldn’t be read." : "Reading allowed pages…")
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 62)
        }.frame(height: 176)
    }
}
