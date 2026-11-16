import SwiftUI

struct AppBackgroundHelpersButton: View {
    @ObservedObject var store: EbbStore
    let appPath: String
    let appName: String
    @State private var presented = false

    var body: some View {
        Button("Helpers…") { presented = true }.buttonStyle(.borderless)
            .help("Inspect background configurations that reference this app")
            .sheet(isPresented: $presented) {
                AppBackgroundHelpersView(state: store.backgroundItemsState, appPath: appPath, appName: appName) { item in
                    store.backgroundItemsState.show(item)
                    store.section = .background
                }.buttonStyle(EbbButtonStyle())
            }
    }
}
