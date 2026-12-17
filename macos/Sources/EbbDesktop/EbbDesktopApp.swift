import SwiftUI

@MainActor
struct EbbDesktopApp<Placement: WorkspaceWindowPlacement>: App {
    @AppStorage("appearance") private var appearance = "system"
    @StateObject private var store = EbbStore(appObservationDefaults: .standard)
    @NSApplicationDelegateAdaptor(EbbAppDelegate.self) private var delegate

    #if EBB_UPDATES
    @StateObject private var updates = AppUpdates()
    #endif

    init() { StartupTiming.mark(.appInitialized) }

    var body: some Scene {
        Placement.apply(to: WorkspaceWindowScene(store: store, appearance: appearance, delegate: delegate))
        .commands {
            #if EBB_UPDATES
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { updates.check() }
                    .disabled(!updates.available || store.cleaning)
                Toggle("Check for Updates Hourly", isOn: $updates.automatic)
            }
            #endif
            CommandGroup(replacing: .help) {
                Button("ebb Help") {
                    store.showCommands = false
                    store.showHelp = true
                }.keyboardShortcut("?", modifiers: .command)
                    .disabled(store.reviewPlan != nil)
            }
            CommandMenu("Navigate") {
                ForEach(Array(SidebarSection.ordered.prefix(9).enumerated()), id: \.element) { index, section in
                    Button(section.rawValue) { store.section = section }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                }
                ForEach(Array(SidebarSection.ordered.dropFirst(9))) { section in
                    Button(section.rawValue) { store.section = section }
                }
            }
            CommandGroup(replacing: .newItem) {
                Button("Refresh") {
                    if store.section == .background { store.backgroundItemsState.requestRefresh() }
                    else { Task { await store.refresh() } }
                }
                    .keyboardShortcut("r")
                    .disabled(store.section == .background && (store.backgroundItemsState.loading || store.backgroundItemsState.isRunning))
                Button("Scan every folder") { Task { await store.scanCurrentLocation() } }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .disabled(store.working)
                Button("Check for changes") { Task { await store.scanSavedLocation(full: false) } }.disabled(store.working || store.status?.last == nil)
                Button("Go to…") { store.showCommands.toggle() }
                    .keyboardShortcut("k")
                    .disabled(store.reviewPlan != nil)
            }
        }
        Settings {
            PreferencesView(store: store)
                .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
                .tint(EbbTheme.tide)
                .frame(width: 720, height: 740)
                .task { await store.loadSettings() }
        }
    }
}
