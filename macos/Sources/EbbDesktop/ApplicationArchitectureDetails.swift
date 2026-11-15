import EbbCore
import EbbRuntime
import SwiftUI

struct ApplicationArchitectureDetails: View {
    let app: ApplicationMetadata
    let previous: Bool
    @StateObject private var state: ApplicationArchitectureState
    private let loads: Bool

    init(app: ApplicationMetadata, previous: Bool, state: ApplicationArchitectureState = .init(), loads: Bool = true) {
        self.app = app; self.previous = previous; _state = StateObject(wrappedValue: state); self.loads = loads
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if previous {
                Text("Check this app’s files again to read its current architectures.").foregroundStyle(EbbTheme.secondary)
            } else {
                switch state.phase {
                case .idle, .reading:
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small).frame(width: 16, height: 16)
                        Text("Reading architectures…").foregroundStyle(EbbTheme.secondary)
                    }
                case .unavailable:
                    Text("Architectures couldn’t be read for this app.").foregroundStyle(EbbTheme.secondary)
                case .ready(let report):
                    Text(report.isUniversal ? "Universal executable" : "Single architecture").font(.system(size: 15, weight: .semibold))
                    ForEach(Array(report.architectures.enumerated()), id: \.offset) { _, architecture in
                        HStack(spacing: 12) {
                            Image(systemName: "cpu").font(.system(size: 18)).foregroundStyle(EbbTheme.green).frame(width: 26)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(architecture.family).font(.system(size: 14, weight: .medium))
                                Text(architecture.name).font(.system(size: 13, design: .monospaced)).foregroundStyle(EbbTheme.secondary).textSelection(.enabled)
                            }
                            Spacer(minLength: 8)
                            Text(DiskFormat.bytes(architecture.size)).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).monospacedDigit()
                        }.padding(.vertical, 4)
                    }
                    Text("Executable size · " + DiskFormat.bytes(report.executableBytes)).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                }
            }
        }.fixedSize(horizontal: false, vertical: true)
            .task(id: ApplicationArchitectureReadKey(app, previous: previous)) {
                if loads && !previous { await state.load(app) }
            }
    }
}
