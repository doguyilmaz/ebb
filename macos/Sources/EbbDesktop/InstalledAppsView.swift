import SwiftUI
import UniformTypeIdentifiers

struct InstalledAppsView: View {
    let store: EbbStore
    @ObservedObject private var state: InstalledAppsState
    @ObservedObject private var updates: AppUpdatesState
    @ObservedObject private var removed: RemovedAppsState
    private let library: InstalledAppsLibraryWorkspace
    @State private var hasPresentedLibrary: Bool
    @State private var dropTarget = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(store: EbbStore, activity: AppActivity? = nil, freshness: AppLibraryFreshnessState? = nil) {
        self.store = store; state = store.appsState; updates = store.appUpdates; removed = store.removedApps
        library = InstalledAppsLibraryWorkspace(store: store, activity: activity, freshness: freshness)
        _hasPresentedLibrary = State(initialValue: store.appsState.page == .library)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                EbbPageHeading(title: "Apps", subtitle: subtitle)
                Spacer(minLength: 0)
                EbbSegmentedControl(label: "Apps view", selection: Binding(get: { state.page }, set: { store.showAppsPage($0) }),
                                    options: AppsPage.allCases, title: pageTitle)
                    .frame(width: 350)
            }.frame(height: 58).padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 10)
            Color.clear.overlay {
                if hasPresentedLibrary || state.page == .library {
                    library.opacity(state.page == .library ? 1 : 0)
                        .animation(EbbMotion.swapAnimation(reduceMotion: reduceMotion), value: state.page == .library)
                        .transition(EbbMotion.swap(reduceMotion: reduceMotion))
                        .allowsHitTesting(state.page == .library).disabled(state.page != .library)
                        .accessibilityElement(children: .contain).accessibilityHidden(state.page != .library)
                }
            }.overlay {
                if state.page == .updates {
                    AppUpdatesView(store: store).transition(EbbMotion.enter(reduceMotion: reduceMotion))
                }
                if state.page == .leftovers {
                    RemovedAppsView(store: store).transition(EbbMotion.enter(reduceMotion: reduceMotion))
                }
            }
                .modifier(StorageWorkspacePanel())
                .padding(.horizontal, StorageWorkspaceLayout.inset)
                .padding(.bottom, StorageWorkspaceLayout.bottomInset)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14).stroke(EbbTheme.tide, lineWidth: 2).padding(12).opacity(dropTarget ? 1 : 0)
                .animation(EbbMotion.fade(reduceMotion: reduceMotion), value: dropTarget).allowsHitTesting(false)
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $dropTarget) { providers in
            ApplicationDropReceiver.receive(providers) { [weak store] result in
                switch result {
                case .success(let url): store?.openApplication(url)
                case .failure(let error): store?.error = error.localizedDescription
                }
            }
        }
        .onChange(of: state.page) { page in
            if page == .library { hasPresentedLibrary = true }
        }
        .task(id: state.page) {
            if state.page == .library, store.section == .apps, store.client != nil { await store.load() }
        }
    }

    private var subtitle: String {
        switch state.page {
        case .library: "Choose an app to check its files and decide what stays."
        case .leftovers: "Review files when an app leaves a watched folder."
        case .updates: "Review updates for apps managed by Homebrew."
        }
    }

    private func pageTitle(_ page: AppsPage) -> String {
        switch page {
        case .library: page.rawValue
        case .leftovers: page.rawValue + (removed.count > 0 ? " · \(removed.count.formatted())" : "")
        case .updates: page.rawValue + (updates.hasInventory && updates.reportedCount > 0 ? " · \(updates.reportedCount.formatted())" : "")
        }
    }
}
