import EbbCore
import SwiftUI

struct AppInspectionKeptFiles: View {
    let report: ApplicationInspectionReport
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Kept on your Mac").font(.system(size: 17, weight: .semibold))
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(report.locations.filter { !$0.canSelectForRemoval }) { location in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(URL(fileURLWithPath: location.path).lastPathComponent).font(.system(size: 14, weight: .medium)).lineLimit(2)
                            Text(location.reason ?? location.keptBecause ?? "This location wasn’t fully checked.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                            Text(location.path).font(.system(size: 12)).foregroundStyle(EbbTheme.muted).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                        }
                    }
                    ForEach(Array(report.issues.enumerated()), id: \.offset) { _, issue in
                        Text(issue.message).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 8)
            }.frame(maxHeight: 300)
        }.padding(22).frame(width: 430, alignment: .leading)
    }
}
