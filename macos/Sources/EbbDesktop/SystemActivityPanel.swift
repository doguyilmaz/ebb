import EbbRuntime
import SwiftUI

struct SystemActivityPanel: View {
    let snapshot: SystemActivitySnapshot?
    let history: SystemActivityHistory
    let phase: SystemActivityPhase
    let paused: Bool
    let togglePause: () -> Void
    let retry: () -> Void
    @StateObject private var presentation: SystemActivityPresentationState
    @State private var showingGuide = false
    @State private var showingFailure = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(snapshot: SystemActivitySnapshot?, history: SystemActivityHistory, phase: SystemActivityPhase, paused: Bool,
         togglePause: @escaping () -> Void, retry: @escaping () -> Void, expanded: SystemActivityMetric? = nil,
         presentation: SystemActivityPresentationState? = nil) {
        self.snapshot = snapshot; self.history = history; self.phase = phase; self.paused = paused
        self.togglePause = togglePause; self.retry = retry
        _presentation = StateObject(wrappedValue: presentation ?? SystemActivityPresentationState(expanded: expanded))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .center, spacing: 16) {
                EbbPageHeading(title: "System activity", subtitle: "What’s using your Mac right now.")
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 5) {
                    if case .unavailable(let message) = phase {
                        Button { showingFailure.toggle() } label: { Label("Readings unavailable", systemImage: "exclamationmark.circle") }
                            .buttonStyle(.borderless).foregroundStyle(EbbTheme.orange)
                            .font(.system(size: 13, weight: .medium)).help("Why readings stopped")
                            .popover(isPresented: $showingFailure) { failureDetails(message) }
                    } else {
                        Text(status).font(.system(size: 13, weight: .medium)).foregroundStyle(EbbTheme.muted)
                    }
                    if let snapshot {
                        Text("Read at \(snapshot.capturedAt.formatted(date: .omitted, time: .standard))")
                            .font(.system(size: 12)).monospacedDigit().foregroundStyle(EbbTheme.muted)
                    }
                }
                if case .unavailable = phase { Button("Try again", action: retry) }
                else {
                    Button(action: togglePause) { Label(paused ? "Resume" : "Pause", systemImage: paused ? "play.fill" : "pause.fill") }
                        .help(paused ? "Start new activity readings" : "Pause activity readings")
                }
                Button { showingGuide.toggle() } label: { Image(systemName: "info.circle") }
                    .buttonStyle(.borderless).help("About these readings")
                    .accessibilityLabel("About activity readings")
                    .popover(isPresented: $showingGuide) { SystemActivityGuide() }
            }.frame(height: 56)

            if let expanded = presentation.expanded {
                SystemActivityMetricCard(metric: expanded, snapshot: snapshot, points: history.points, phase: phase, expanded: true) { changeExpansion(nil) }
                    .frame(maxHeight: .infinity).transition(.opacity)
            } else {
                HStack(spacing: 16) {
                    ForEach(SystemActivityMetric.allCases) { metric in
                        SystemActivityMetricCard(metric: metric, snapshot: snapshot, points: history.points, phase: phase) { changeExpansion(metric) }
                            .frame(maxWidth: .infinity)
                    }
                }.frame(height: 212)
                SystemActivityProcesses(snapshot: snapshot, phase: phase, state: presentation.processes).frame(maxHeight: .infinity)
            }
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onExitCommand { presentation.expanded = nil }
            .onChange(of: phase) { _ in showingFailure = false }
    }

    private var status: String {
        switch phase {
        case .loading: "Starting new readings…"
        case .live: "Live · every 2 seconds"
        case .paused: "Paused"
        case .unavailable: "Readings unavailable"
        }
    }

    private func changeExpansion(_ metric: SystemActivityMetric?) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) { presentation.expanded = metric }
    }

    private func failureDetails(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Readings stopped").font(.system(size: 18, weight: .semibold))
            Text(message).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
            if snapshot != nil {
                Text("The last successful readings stay visible. Try again to start a new reading.")
                    .font(.system(size: 14)).foregroundStyle(EbbTheme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(22).frame(width: 350)
    }
}
