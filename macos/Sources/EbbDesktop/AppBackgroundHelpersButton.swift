import SwiftUI

struct AppBackgroundHelpersButton: View {
    @ObservedObject var store: EbbStore
    let appPath: String
    let appName: String
    var context: AppBackgroundReferenceContext = .installed
    @State private var presented = false

    var body: some View {
        Button("Helpers…") {
            if context.historicalIdentifier != nil { store.backgroundItemsState.requestRefresh() }
            presented = true
        }.buttonStyle(.borderless)
            .help(context.historicalIdentifier == nil ? "Inspect background configurations that reference this app" : "Check configurations that reference the earlier app path or identifier")
            .sheet(isPresented: $presented) {
                AppBackgroundHelpersView(state: store.backgroundItemsState, appPath: appPath, appName: appName, context: context) { item in
                    store.backgroundItemsState.show(item)
                    store.section = .background
                }.buttonStyle(EbbButtonStyle())
            }
    }
}
