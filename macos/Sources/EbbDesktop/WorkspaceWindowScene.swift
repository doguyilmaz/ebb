import SwiftUI

struct WorkspaceWindowScene: Scene {
    let store: EbbStore
    let appearance: String
    let delegate: EbbAppDelegate

    var body: some Scene {
        WindowGroup("ebb") {
            DesktopView(store: store)
                .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
                .tint(EbbTheme.tide)
                .frame(minWidth: WorkspaceWindowSizing.minimum.width, idealWidth: WorkspaceWindowSizing.preferred.width,
                       minHeight: WorkspaceWindowSizing.minimum.height, idealHeight: WorkspaceWindowSizing.preferred.height)
                .background(WorkspaceWindowAnchor(store: store).frame(width: 0, height: 0))
                .onAppear { delegate.configure(store: store) }
                .onOpenURL { store.openApplication($0) }
                .task { await store.connect() }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
    }
}
