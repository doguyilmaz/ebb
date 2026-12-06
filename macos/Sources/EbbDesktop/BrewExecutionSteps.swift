import EbbRuntime
import SwiftUI

struct BrewExecutionSteps: View {
    let phase: BrewExecutionPhase
    let stopping: Bool

    private static let labels = ["Check setup", "Run command", "Verify result"]

    private var current: Int {
        switch phase {
        case .validating: 0
        case .applying: 1
        case .checkingInventory: 2
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ForEach(Self.labels.indices, id: \.self) { index in
                let reached = index <= current
                let symbol = index < current ? "checkmark.circle.fill" : index == current ? "circle.fill" : "circle"
                HStack(spacing: 5) {
                    Image(systemName: symbol)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(reached ? EbbTheme.tide : EbbTheme.muted)
                        .frame(width: 12)
                    Text(Self.labels[index])
                        .font(EbbTheme.caption)
                        .foregroundStyle(index == current ? EbbTheme.ink : EbbTheme.secondary)
                }
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Homebrew progress")
        .accessibilityValue(stopping ? "Stopping during \(Self.labels[current].lowercased())" : Self.labels[current])
    }
}
