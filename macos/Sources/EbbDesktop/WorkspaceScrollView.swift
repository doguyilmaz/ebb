import SwiftUI

struct WorkspaceScrollView<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView {
            content().frame(maxWidth: .infinity).background(ScrollGutterAnchor().frame(width: 0, height: 0))
        }
    }
}
