import EbbCore
import SwiftUI

struct RemovedAppsView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: RemovedAppsState
    @State private var showsDetails = false

    init(store: EbbStore) { self.store = store; state = store.removedApps }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider().opacity(0.5)
            if !store.supportsAppObservation {
                EmptyState(title: "A newer ebb engine is needed", message: "Connect to an engine that supports watching app changes. Your app library is still available.", symbol: "app.badge") { EmptyView() }
            } else if !store.watchesRemovedApps {
                AppWatchWelcome(startSession: { store.setApplicationObservation(true) },
                                startEveryLaunch: store.startApplicationObservationOnEveryLaunch)
                    .disabled(!store.canEnableApplicationObservation)
            } else if state.count == 0, let destination = state.reviewDestination, state.phase == .watching {
                unavailable(destination)
            } else if state.count == 0 {
                EmptyState(title: emptyTitle, message: emptyMessage, symbol: "app.dashed") {
                    if case .failed = state.phase {
                        Button("Restart watch") { store.retryApplicationObservation() }.disabled(!store.applicationObservationMayRead)
                    }
                }
            } else {
                HStack(spacing: 0) {
                    VStack(spacing: 12) {
                        EbbSearchField(prompt: "Find an app", text: $state.query).padding(.horizontal, 18).padding(.top, 16)
                        HStack {
                            Text(state.selectionOutsideSearch ? "Open app outside search" : listCount).monospacedDigit().help(listCount)
                            Spacer()
                            if state.selectionOutsideSearch, let selected = state.selected {
                                Button("Show open app") { state.query = "" }
                                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                                    .help("Clear the search and show " + selected.application.name)
                                    .accessibilityLabel("Show " + selected.application.name + " in the list")
                            } else {
                                Text("Recent first")
                            }
                        }.font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(1).padding(.horizontal, 18)
                        InstalledAppsList(listing: state.appListing, running: [],
                                          selection: Binding(get: { state.selectionOutsideSearch ? nil : state.selected?.application.path },
                                                             set: { path in
                                                                 if let match = state.listing.first(where: { FilePathKey.matches($0.application.path, path) }) {
                                                                     state.select(match)
                                                                 }
                                                             }),
                                          context: state.listContext, captions: state.captions, position: state.listPosition, accessibilityLabel: "Applications with files to review", cachedIconsOnly: true)
                            .id(ObjectIdentifier(state.listPosition))
                            .overlay(alignment: .top) {
                                if state.listing.isEmpty {
                                    Text("No matching apps").font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                                        .padding(.top, 22)
                                }
                            }
                    }.frame(width: AppWorkspaceMetrics.libraryWidth)
                    Divider()
                    if let selected = state.selected { RemovedAppDetail(store: store, entry: selected).id(selected.id) }
                    else if let destination = state.reviewDestination { unavailable(destination) }
                    else { EmptyState(title: "Select an earlier app", message: "Its remaining files and check status appear here.", symbol: "app.dashed") { EmptyView() } }
                }.background(EbbTheme.panel.opacity(0.35))
            }
        }.task(id: state.phase == .watching ? state.selectedID : nil) {
            guard !Task.isCancelled, store.section == .apps, store.appsState.page == .leftovers,
                  store.watchesRemovedApps, let selected = state.selected else { return }
            store.inspectRemovedApplication(selected)
        }
    }

    private func unavailable(_ destination: InstalledAppsState.ReviewDestination) -> some View {
        EmptyState(title: "Reviewed app unavailable",
                   message: "The current watch has no matching observation for " + destination.name + ". Its files are kept.",
                   symbol: "app.dashed") { EmptyView() }
    }

    private var listCount: String {
        let visible = state.listing.count
        if visible != state.count { return "\(visible.formatted()) of \(state.count.formatted()) apps" }
        return "\(visible.formatted()) \(visible == 1 ? "app" : "apps")"
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            ZStack {
                Image(systemName: isWaiting ? "clock" : state.automaticChecksNeedAttention ? "exclamationmark.circle" : "eye").opacity(state.isChecking ? 0 : 1)
                if state.isChecking { ProgressView().controlSize(.small) }
            }.frame(width: 18, height: 18).foregroundStyle(state.automaticChecksNeedAttention ? EbbTheme.orange : EbbTheme.secondary)
            Text(statusTitle).font(.system(size: 14)).lineLimit(1).accessibilityIdentifier("app-watch-status")
            if state.session != nil || state.phase != .off {
                Button { showsDetails = true } label: { Image(systemName: "info.circle") }
                    .buttonStyle(.borderless).help("Checked locations and watch status").accessibilityLabel("Checked locations and watch status")
                    .popover(isPresented: $showsDetails) { RemovedAppsStatusPopover(state: state, startsOnLaunch: store.startsAppWatchOnLaunch) }
            }
            Spacer(minLength: 16)
            if store.watchesRemovedApps {
                Button("Check now") {
                    if state.phase == .waiting || state.phase == .off { store.retryApplicationObservation() }
                    else { state.refresh() }
                }.disabled(!store.applicationObservationMayRead || state.isRequesting || state.phase.isChanging || !(state.phase.isEnabled || state.phase == .waiting || state.phase == .off))
                    .accessibilityIdentifier("app-watch-check")
                Button("Stop & forget") { store.setApplicationObservation(false) }.disabled(state.phase == .stopping)
                    .accessibilityIdentifier("app-watch-stop")
            }
        }.padding(.horizontal, 24).frame(height: 48)
    }
    private var isWaiting: Bool { state.waitingForTask || state.phase == .waiting || store.watchesRemovedApps && state.phase == .off }
    private var statusTitle: String {
        if state.waitingForTask { return "Waiting for the current task" }
        switch state.phase {
        case .off: return store.watchesRemovedApps ? "Waiting to start app watch" : "App watch is off"
        case .waiting: return "Waiting for the current task"
        case .starting: return "Preparing app watch…"
        case .stopping: return "Stopping watch…"
        case .watching: return state.isChecking ? "Checking app locations…" : state.automaticChecksNeedAttention ? "Manual checks available" : "Watching app changes"
        case .needsRefresh: return "Some locations need another check"
        case .failed: return "Watch needs attention"
        }
    }
    private var emptyTitle: String {
        switch state.phase {
        case .off, .waiting: "Waiting to watch app changes"
        case .starting: "Getting ready to watch"
        case .failed, .needsRefresh: "Let’s check app locations"
        default: "Nothing left behind to review"
        }
    }
    private var emptyMessage: String {
        switch state.phase {
        case .off, .waiting: "It starts when the current task finishes. You can keep using ebb."
        case .starting: "Reading the app locations. You can keep using ebb."
        case .failed, .needsRefresh: "Your files are kept. Open watch details, then check again when you’re ready."
        default: "When an app leaves the checked locations, it appears here. Keep ebb open while removing apps."
        }
    }
}
