import EbbRuntime
import SwiftUI

struct SystemActivityProcesses: View {
    let snapshot: SystemActivitySnapshot?
    let phase: SystemActivityPhase
    @ObservedObject var state: SystemActivityProcessState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Top processes").font(.system(size: 18, weight: .semibold))
                    Text(summary).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1).help(summary)
                }
                Spacer(minLength: 12)
                Button { state.copyReadings(for: state.rank) } label: { Label("Copy readings", systemImage: "doc.on.doc") }
                    .buttonStyle(.borderless).font(.system(size: 13)).fixedSize().disabled(processes.isEmpty)
                    .help("Copy selected rows, or all displayed rows when none are selected")
                Picker("Rank processes by", selection: $state.rank) {
                    ForEach(SystemActivityProcessRank.allCases, id: \.self) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Rank processes by").frame(width: 180)
            }.padding(.bottom, 14)
            SystemActivityProcessTable(rows: processes, state: state).id(ObjectIdentifier(state))
                .overlay {
                    if processes.isEmpty {
                        VStack(spacing: 8) {
                            Text(processesUnavailable ? "Process readings unavailable" : snapshot == nil ? "Waiting for process readings" : "No readable processes")
                                .font(.system(size: 15, weight: .medium))
                            Text("Some processes may be protected by macOS.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        }.padding(.top, 34).frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false)
                    }
                }
            HStack(spacing: 12) {
                Text("CPU: 100% = one core").foregroundStyle(EbbTheme.muted)
                Spacer(minLength: 4)
                Text(snapshot?.networkName.map { "Network · \($0)" } ?? (phase == .loading ? "Reading network…" : "Primary network unavailable")).foregroundStyle(EbbTheme.muted).lineLimit(1)
            }.font(.system(size: 12)).padding(.top, 10)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var processes: [SystemActivityProcess] { (state.rank == .memory ? snapshot?.topMemory : snapshot?.topCPU) ?? [] }
    private var processesUnavailable: Bool {
        if snapshot == nil, case .unavailable = phase { return true }
        return snapshot?.processReadFailed == true
    }
    private var summary: String {
        if processesUnavailable { return "macOS didn’t provide a process list." }
        guard let snapshot else { return "Reading what macOS makes available…" }
        let prefix: String
        if case .unavailable = phase { prefix = "Last reading · " } else { prefix = "" }
        let rates = state.rank == .cpu && !processes.isEmpty && !processes.contains { $0.cpuPercent?.isFinite == true } ? "CPU rates unavailable · " : ""
        return "\(prefix)\(rates)\(snapshot.readableProcesses) readable of \(snapshot.listedProcesses) listed · showing up to 20\(snapshot.processLimitHit ? " · collection limited" : "")"
    }
}
