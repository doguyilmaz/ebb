import EbbRuntime
import SwiftUI

struct SystemActivityMemoryGuide: View {
    let memory: SystemActivityMemory
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Memory, explained").font(.system(size: 18, weight: .semibold))
            Text("Active use combines active, wired and compressed pages. It isn’t Activity Monitor’s memory pressure or a cleanup recommendation.")
                .font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
            row("Active", memory.active)
            row("Wired", memory.wired)
            row("Compressed", memory.compressed)
            Divider()
            row("Inactive", memory.inactive)
            row("Free, including speculative", memory.free)
            HStack { Text("Swap in use"); Spacer(); Text(memory.swapUsed.map { SystemActivityFormat.memory($0) } ?? "—").monospacedDigit() }
        }.font(.system(size: 14)).padding(22).frame(width: 370)
    }

    private func row(_ title: String, _ value: UInt64) -> some View {
        HStack { Text(title); Spacer(); Text(SystemActivityFormat.memory(value)).monospacedDigit() }
    }
}
