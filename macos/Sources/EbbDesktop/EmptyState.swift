import SwiftUI

struct EmptyState<Actions: View>: View {
    let title: String
    let message: String
    let symbol: String
    var background: Color = EbbTheme.paper
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 25)).foregroundStyle(EbbTheme.muted)
            Text(title).font(EbbTheme.heading)
            Text(message).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .multilineTextAlignment(.center).frame(maxWidth: 450)
                .frame(minHeight: 34, alignment: .top)
            actions()
        }.padding(30).frame(maxWidth: .infinity, maxHeight: .infinity)
            .font(EbbTheme.body).foregroundStyle(EbbTheme.ink).background(background).buttonStyle(EbbButtonStyle())
    }
}
