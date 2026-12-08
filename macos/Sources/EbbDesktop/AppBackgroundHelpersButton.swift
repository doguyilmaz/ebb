import EbbRuntime
import SwiftUI

@MainActor
struct AppBackgroundHelperScope {
    let store: EbbStore
    let appPath: String
    let appName: String
    var context: AppBackgroundReferenceContext = .installed

    func open(_ item: BackgroundItem) -> Bool {
        guard store.section == .apps, store.backgroundItemsState.show(item) else { return false }
        store.section = .background
        return true
    }
}

struct AppBackgroundHelpersButton: View {
    var context: AppBackgroundReferenceContext = .installed
    let open: () -> Void
    var body: some View {
        Button("Helpers", action: open)
            .help(context.historicalIdentifier == nil ? "Inspect background configurations that reference this app" : "Check configurations that reference the earlier app path or identifier")
    }
}
