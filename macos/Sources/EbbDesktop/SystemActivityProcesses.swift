import EbbRuntime
import SwiftUI

struct SystemActivityProcesses: View {
    let snapshot: SystemActivitySnapshot?
    let phase: SystemActivityPhase
    @State private var byMemory = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Top processes").font(.system(size: 18, weight: .semibold))
                    Text(summary).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1)
                }
                Spacer(minLength: 12)
                Picker("Rank processes by", selection: $byMemory) {
                    Text("CPU").tag(false)
                    Text("Memory").tag(true)
                }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Rank processes by").frame(width: 180)
            }.padding(.bottom, 14)
            HStack(spacing: 18) {
                Text("PROCESS").frame(maxWidth: .infinity, alignment: .leading)
                Text("PID").frame(width: 64, alignment: .trailing)
                Text("CPU").frame(width: 100, alignment: .trailing)
                Text("MEMORY").frame(width: 110, alignment: .trailing)
            }.font(.system(size: 11, weight: .semibold)).foregroundStyle(EbbTheme.muted).padding(.horizontal, 14).padding(.vertical, 10)
            Divider()
            if processes.isEmpty {
                VStack(spacing: 8) {
                    Text(processesUnavailable ? "Process readings unavailable" : snapshot == nil ? "Waiting for process readings" : "No readable processes")
                        .font(.system(size: 15, weight: .medium))
                    Text("Some processes may be protected by macOS.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                WorkspaceScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(processes) { process in
                            HStack(spacing: 18) {
                                Text(process.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                                    .truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                                    .help(process.name)
                                Text("\(process.id.pid)").frame(width: 64, alignment: .trailing).foregroundStyle(EbbTheme.muted)
                                Text(SystemActivityFormat.percent(process.cpuPercent.map { $0 / 100 })).frame(width: 100, alignment: .trailing)
                                Text(SystemActivityFormat.memory(process.residentBytes)).frame(width: 110, alignment: .trailing)
                            }.font(.system(size: 13)).monospacedDigit().padding(.horizontal, 14).frame(height: 38)
                            Divider().overlay(EbbTheme.line.opacity(0.5))
                        }
                    }
                }
            }
            HStack(spacing: 12) {
                Text("CPU: 100% = one core").foregroundStyle(EbbTheme.muted)
                Spacer(minLength: 4)
                Text(snapshot?.networkName.map { "Network · \($0)" } ?? (phase == .loading ? "Reading network…" : "Primary network unavailable")).foregroundStyle(EbbTheme.muted).lineLimit(1)
            }.font(.system(size: 12)).padding(.top, 10)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var processes: [SystemActivityProcess] { (byMemory ? snapshot?.topMemory : snapshot?.topCPU) ?? [] }
    private var processesUnavailable: Bool {
        if snapshot == nil, case .unavailable = phase { return true }
        return snapshot?.processReadFailed == true
    }
    private var summary: String {
        if processesUnavailable { return "macOS didn’t provide a process list." }
        guard let snapshot else { return "Reading what macOS makes available…" }
        let prefix: String
        if case .unavailable = phase { prefix = "Last reading · " } else { prefix = "" }
        return "\(prefix)\(snapshot.readableProcesses) readable of \(snapshot.listedProcesses) listed · showing up to 20\(snapshot.processLimitHit ? " · collection limited" : "")"
    }
}
