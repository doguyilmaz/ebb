import EbbRuntime
import SwiftUI

struct SystemActivityMemoryGuide: View {
    let memory: SystemActivityMemory
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Memory, explained").font(.system(size: 18, weight: .semibold))
                Spacer(minLength: 8)
                Text("\(SystemActivityFormat.memory(memory.total)) installed").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
            }
            VStack(alignment: .leading, spacing: 6) {
                SystemActivityPressureLabel(pressure: memory.pressure)
                Text(memory.pressure?.explanation ?? "macOS didn’t provide a pressure reading.")
                    .font(.system(size: 14)).lineLimit(2).frame(height: 36, alignment: .topLeading)
                Text("The chart shows active, wired and compressed memory. Pressure is a separate macOS reading.")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
            }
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
