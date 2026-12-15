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
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                EbbPageHeading(title: "System activity", subtitle: "See what’s using CPU, memory, disk and network.")
                VStack(alignment: .trailing, spacing: 5) {
                    if case .unavailable(let message) = phase {
                        Button { showingFailure.toggle() } label: { Label("Readings unavailable", systemImage: "exclamationmark.circle") }
                            .buttonStyle(.borderless).foregroundStyle(EbbTheme.orange)
                            .font(.system(size: 13, weight: .medium)).help("Why readings stopped")
                            .popover(isPresented: $showingFailure) { failureDetails(message) }
                    } else {
                        Text(status).font(EbbTheme.caption.weight(.medium)).foregroundStyle(phase == .live ? EbbTheme.tide : EbbTheme.secondary)
                    }
                    if let snapshot {
                        Text("\(phase == .live ? "Read at" : "Last read at") \(snapshot.capturedAt.formatted(date: .omitted, time: .standard))")
                            .font(EbbTheme.caption).monospacedDigit().foregroundStyle(EbbTheme.muted)
                    }
                }.frame(width: 153, alignment: .trailing)
                if case .unavailable = phase { Button("Try again", action: retry) }
                else {
                    Button(action: togglePause) { Label(paused ? "Resume" : "Pause", systemImage: paused ? "play.fill" : "pause.fill") }
                        .help(paused ? "Start new activity readings" : "Pause activity readings")
                }
                Button { showingGuide.toggle() } label: { Image(systemName: "info.circle") }
                    .buttonStyle(.borderless).help("About these readings")
                    .accessibilityLabel("About activity readings")
                    .popover(isPresented: $showingGuide) { SystemActivityGuide() }
            }.padding(.horizontal, 24).frame(height: 78)

            ZStack {
                if let expanded = presentation.expanded {
                    SystemActivityMetricCard(metric: expanded, snapshot: snapshot, points: history.points, phase: phase, expanded: true) { presentation.expanded = nil }
                        .transition(EbbMotion.swap(reduceMotion: reduceMotion))
                } else {
                    // Retire the process table and its copy actions immediately on expansion.
                    overview.transition(.asymmetric(insertion: EbbMotion.swap(reduceMotion: reduceMotion), removal: .identity))
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .modifier(StorageWorkspacePanel())
                .padding(.horizontal, StorageWorkspaceLayout.inset)
                .padding(.bottom, StorageWorkspaceLayout.bottomInset)
        }
            .onExitCommand { presentation.expanded = nil }
            .onChange(of: phase) { _ in showingFailure = false }
    }

    private var overview: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(SystemActivityMetric.allCases) { metric in
                    if metric != .cpu { WorkspaceDivider(axis: .vertical) }
                    SystemActivityMetricCard(metric: metric, snapshot: snapshot, points: history.points, phase: phase) { presentation.expanded = metric }
                }
            }.frame(height: 214)
            WorkspaceDivider()
            SystemActivityProcesses(snapshot: snapshot, phase: phase, state: presentation.processes)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var status: String {
        switch phase {
        case .loading: "Starting new readings…"
        case .live: "Live readings"
        case .paused: "Paused"
        case .unavailable: "Readings unavailable"
        }
    }

    private func failureDetails(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Readings stopped").font(EbbTheme.heading)
            Text(message).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
            if snapshot != nil {
                Text("The last successful readings stay visible. Try again to start a new reading.")
                    .font(.system(size: 14)).foregroundStyle(EbbTheme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(22).frame(width: 350)
    }
}
