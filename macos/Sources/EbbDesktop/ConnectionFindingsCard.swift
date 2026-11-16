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
                    Button("Review…") { reviewing = true }
                        .disabled(findings.isEmpty || !connected || failed || busy)
                        .fixedSize()
                        .popover(isPresented: $reviewing) {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Hidden from cleanup").font(EbbTheme.strong(17))
                                Text("Showing a suggestion again does not remove its files.")
                                    .font(EbbTheme.body(13)).foregroundStyle(EbbTheme.secondary)
                                WorkspaceScrollView {
                                    VStack(alignment: .leading, spacing: 14) {
                                        ForEach(findings) { finding in
                                            HStack(spacing: 12) {
                                                Text(finding.title).lineLimit(2).help(finding.title)
                                                Spacer(minLength: 0)
                                                Button("Show again") { restore(finding) }
                                                    .disabled(busy || failed || !connected).fixedSize()
                                            }
                                        }
                                        if findings.isEmpty { Text("No hidden suggestions remain.").foregroundStyle(EbbTheme.secondary) }
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }.padding(20).frame(width: 460, height: 320)
                        }
                }.frame(height: 28)
                Text(summary).font(EbbTheme.body(13)).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(2).frame(height: 32, alignment: .topLeading)
            }
        }.frame(height: 100)
    }
}
