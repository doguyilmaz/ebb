import EbbCore
import SwiftUI

struct SourcesView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var store: EbbStore
    @AppStorage("sources.packages") private var packages = false
    @StateObject private var loadingGate = DelayedLoadingGate()
    private var isWaiting: Bool { phase.isLoading || (phase == .unloaded && store.loading) }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 24) {
                EbbPageHeading(title: "Storage insights", subtitle: packages ? "Find shared dependencies and see where each package lives." : "See how folders, apps and file types use your space.")
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 6) {
                    Picker("Storage insight", selection: $packages) {
                        Text("Space flows").tag(false)
                        Text("Packages").tag(true)
                    }.labelsHidden().pickerStyle(.segmented).frame(width: 232)
                    InsightsStatusBar(phase: phase, noun: packages ? "packages" : "space flows") { Task { await store.load(force: true) } }
                }.frame(width: 360)
            }.frame(height: 60).padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 14)
            Divider().opacity(0.5)
            ZStack {
                insight.id(packages).transition(EbbMotion.enter(reduceMotion: reduceMotion))
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear { loadingGate.update(loading: isWaiting) }
            .onChange(of: isWaiting) { loadingGate.update(loading: $0) }
    }

    @ViewBuilder private var insight: some View {
        if packages, let inventory = store.packages {
            PackageWorkspace(store: store, state: store.packageBrowser, inventory: inventory)
        } else if !packages, let graph = store.sources {
            if graph.nodes.isEmpty {
                EmptyState(title: "No mapped storage to show", message: "Files may be empty or share storage outside this folder.", symbol: "point.3.connected.trianglepath.dotted") { EmptyView() }
            } else { SourceGraphPanel(store: store, graph: graph) }
        } else if isWaiting && !loadingGate.isVisible {
            Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            EmptyState(title: emptyTitle, message: emptyMessage, symbol: packages ? "shippingbox" : "chart.bar.xaxis") {
                if phase.error != nil { Button("Try again") { Task { await store.load(force: true) } } }
            }
        }
    }

    private var phase: InsightsReadPhase { packages ? store.packagePhase : store.sourcePhase }
    private var emptyTitle: String {
        if phase.isLoading || (phase == .unloaded && store.loading) { return packages ? "Reading packages…" : "Reading space flows…" }
        if phase.error != nil { return packages ? "Packages couldn’t be read" : "Space flows couldn’t be read" }
        return "Include your folders in a scan"
    }
    private var emptyMessage: String {
        if phase.isLoading || (phase == .unloaded && store.loading) { return "Results will appear here when they’re ready." }
        if phase.error != nil { return "Your scan is still available. Try reading this insight again." }
        return packages ? "Scan your home or a project folder to inspect project dependencies and Bun’s package cache." : "Space flows appear after a scan."
    }
}
