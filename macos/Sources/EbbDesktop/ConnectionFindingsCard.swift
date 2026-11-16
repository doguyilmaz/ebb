import EbbCore
import SwiftUI

struct ConnectionFindingsCard: View {
    let findings: [FindingView]
    let loaded: Bool
    let connected: Bool
    let failed: Bool
    let busy: Bool
    let restore: (FindingView) -> Void
    @State private var reviewing = false
    @State private var reviewHeight: CGFloat = 320

    private var summary: String {
        if !connected { return "Connect to read hidden cleanup suggestions." }
        if failed { return "Couldn’t refresh hidden suggestions. Retry above." }
        if !loaded { return "Reading hidden cleanup suggestions…" }
        return findings.isEmpty ? "No cleanup suggestions are hidden." : "\(findings.count) hidden from cleanup. Show them again here."
    }

    var body: some View {
        EbbCard(minimumHeight: 100) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Text("Ignored findings").font(EbbTheme.strong(15))
                    Spacer(minLength: 8)
                    Button("Review…") {
                        reviewHeight = ConnectionFindingsReview.preferredHeight(count: findings.count)
                        reviewing = true
                    }
                        .disabled(findings.isEmpty || !connected || failed || busy)
                        .fixedSize()
                        .popover(isPresented: $reviewing) {
                            ConnectionFindingsReview(findings: findings, enabled: !busy && !failed && connected, height: reviewHeight, restore: restore)
                        }
                }.frame(height: 28)
                Text(summary).font(EbbTheme.body(13)).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(2).frame(height: 32, alignment: .topLeading)
            }
        }.frame(height: 100)
    }
}
