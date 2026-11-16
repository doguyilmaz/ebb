import EbbCore
import SwiftUI

struct ConnectionFindingsReview: View {
    let findings: [FindingView]
    let enabled: Bool
    var height: CGFloat = 320
    let restore: (FindingView) -> Void

    static func preferredHeight(count: Int) -> CGFloat {
        112 + CGFloat(min(max(count, 1), 5)) * 40
    }

    var body: some View {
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
                                .disabled(!enabled).fixedSize()
                        }
                    }
                    if findings.isEmpty { Text("No hidden suggestions remain.").foregroundStyle(EbbTheme.secondary) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.padding(20).frame(width: 460, height: height)
    }
}
