import SwiftUI

struct SystemActivityView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var monitor = SystemActivityMonitor()
    @State private var paused = false
    @State private var revision = 0

    var body: some View {
        SystemActivityPanel(snapshot: monitor.latest, history: monitor.history, phase: monitor.phase, paused: paused,
            togglePause: { paused.toggle() }, retry: { revision += 1 })
            .task(id: "\(scenePhase == .active && !paused)-\(revision)") {
                if scenePhase == .active, !paused { await monitor.observe() }
                else { monitor.suspend() }
            }
    }
}
