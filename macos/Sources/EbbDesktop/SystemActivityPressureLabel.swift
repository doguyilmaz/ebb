import EbbRuntime
import SwiftUI

struct SystemActivityPressureLabel: View {
    let pressure: SystemActivityMemoryPressure?
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(pressure?.color ?? EbbTheme.muted).frame(width: 6, height: 6).accessibilityHidden(true)
            Text(pressure?.title ?? "Pressure unavailable").lineLimit(1)
        }.font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.secondary)
            .accessibilityElement(children: .ignore).accessibilityLabel(pressure?.title ?? "Memory pressure unavailable")
    }
}
