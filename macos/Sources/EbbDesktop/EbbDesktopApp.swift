import SwiftUI

@main
@MainActor
struct EbbDesktopApp: App {
    @AppStorage("appearance") private var appearance = "system"
    @StateObject private var store = EbbStore()
    @NSApplicationDelegateAdaptor(EbbAppDelegate.self) private var delegate

    init() { NativeFonts.register() }

    var body: some Scene {
        WindowGroup("ebb") {
            DesktopView(store: store)
                .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
                .frame(minWidth: 1080, idealWidth: 1200, minHeight: 700, idealHeight: 820)
                .onAppear { delegate.store = store }
                .task { await store.connect() }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Refresh") { Task { await store.refresh() } }
                    .keyboardShortcut("r")
                Button("Scan again") { Task { await store.scan() } }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .disabled(store.working)
                Button("Go to…") { store.showCommands.toggle() }
                    .keyboardShortcut("k")
                    .disabled(store.reviewPlan != nil)
            }
        }
        Settings {
            PreferencesView(store: store)
                .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
                .frame(width: 720, height: 740)
                .task { await store.loadSettings() }
        }
    }
}
