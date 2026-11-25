import SwiftUI

struct PlanReviewSummary: View {
    let tallies: [PlanReviewTally]
    let bytes: UInt64
    let completed: Bool

    var body: some View {
        HStack(spacing: 18) {
            if tallies.isEmpty {
                Text(completed ? "No completed actions" : "No planned actions")
                    .foregroundStyle(EbbTheme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    composition
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(tallies, id: \.title) { tally in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tally.count.formatted()).font(EbbTheme.heading).monospacedDigit()
                                Text(tally.title).font(EbbTheme.caption)
                                    .foregroundStyle(tally.tone == .caution ? EbbTheme.warning : EbbTheme.secondary)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(tally.count.formatted()) \(tally.title)")
                        }
                    }
                }
            }
            WorkspaceDivider(axis: .vertical).frame(height: 36)
            VStack(alignment: .trailing, spacing: 2) {
                Text(DiskFormat.bytes(bytes)).font(EbbTheme.number)
                Text(completed ? "Completed item size" : "Planned item size")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }
            .frame(width: 142, alignment: .trailing)
            .accessibilityElement(children: .combine)
            .help(completed ? "Reported sizes for completed actions, including files moved to Trash."
                  : "Estimated size of the files in planned actions.")
        }
        .padding(.horizontal, 16)
        .frame(height: 66)
        .modifier(StorageWorkspacePanel())
    }

    private var composition: some View {
        let total = tallies.reduce(CGFloat.zero) { $0 + CGFloat($1.count) }
        return GeometryReader { geometry in
            HStack(spacing: 0) {
                ForEach(tallies, id: \.title) { tally in
                    Rectangle().fill(color(for: tally.tone))
                        .frame(width: geometry.size.width * (CGFloat(tally.count) / total))
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }

    private func color(for tone: PlanReviewTally.Tone) -> Color {
        switch tone {
        case .action: EbbTheme.tide
        case .kept: EbbTheme.control
        case .caution: EbbTheme.warning
        }
    }
}
