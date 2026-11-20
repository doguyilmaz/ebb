import SwiftUI

@main
@MainActor
struct EbbDesktopApp: App {
    @AppStorage("appearance") private var appearance = "system"
    @StateObject private var store = EbbStore()
    @NSApplicationDelegateAdaptor(EbbAppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup("ebb") {
            DesktopView(store: store)
                .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
                .tint(EbbTheme.tideFill)
                .frame(minWidth: 1200, idealWidth: 1380, minHeight: 740, idealHeight: 900)
                .background(WorkspaceWindowAnchor(store: store).frame(width: 0, height: 0))
                .onAppear { delegate.configure(store: store) }
                .onOpenURL { store.openApplication($0) }
                .task { await store.connect() }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .help) {
                Button("ebb Help") {
                    store.showCommands = false
                    store.showHelp = true
                }.keyboardShortcut("?", modifiers: .command)
                    .disabled(store.reviewPlan != nil)
            }
            CommandMenu("Navigate") {
                ForEach(Array(SidebarSection.allCases.prefix(9).enumerated()), id: \.element) { index, section in
                    Button(section.rawValue) { store.section = section }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                }
                ForEach(Array(SidebarSection.allCases.dropFirst(9))) { section in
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
                Button("Scan every folder") { Task { await store.scan(root: store.status?.last?.root, full: true) } }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                    .disabled(store.working)
                Button("Check for changes") { Task { await store.scan(root: store.status?.last?.root, full: false) } }.disabled(store.working || store.status?.last == nil)
                Button("Go to…") { store.showCommands.toggle() }
                    .keyboardShortcut("k")
                    .disabled(store.reviewPlan != nil)
            }
        }
        Settings {
            PreferencesView(store: store)
                .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
                .tint(EbbTheme.tideFill)
                .frame(width: 720, height: 740)
                .task { await store.loadSettings() }
        }
    }
}
