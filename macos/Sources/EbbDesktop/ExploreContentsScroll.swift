import AppKit
import SwiftUI

/// Give the scroll document its own hosting view so the workspace focus
/// search can reach the AppKit map without visiting the list's row controls.
struct ExploreContentsScroll<Content: View>: NSViewRepresentable {
    @ViewBuilder let contents: () -> Content

    func makeNSView(context: Context) -> NSHostingView<AnyView> {
        let view = NSHostingView(rootView: root(in: context.environment))
        if #available(macOS 13.0, *) { view.sizingOptions = [] }
        return view
    }

    func updateNSView(_ view: NSHostingView<AnyView>, context: Context) {
        view.rootView = root(in: context.environment)
    }

    private func root(in environment: EnvironmentValues) -> AnyView {
        AnyView(WorkspaceScrollView(content: contents)
            .environment(\.colorScheme, environment.colorScheme)
            .disabled(!environment.isEnabled))
    }
}
