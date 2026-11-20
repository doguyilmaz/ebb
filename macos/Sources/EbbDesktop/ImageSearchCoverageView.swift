import EbbRuntime
import SwiftUI

struct ImageSearchCoverageView: View {
    let result: ImageCatalogComparisonResult
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Comparison coverage").font(.system(size: 17, weight: .semibold))
            let items = result.comparison.pdfPageCount == nil ? "images" : "PDFs"
            Text("\(result.comparison.ranked.count.formatted()) \(items) compared. \((result.catalogSkipped.count + result.comparison.skipped.count).formatted()) skipped.").font(.system(size: 13))
            if result.summary.incompleteDirectories > 0 || result.summary.problems > 0 {
                Text("\(result.summary.incompleteDirectories.formatted()) incomplete folders · \(result.summary.problems.formatted()) read issues").font(.system(size: 13)).foregroundStyle(EbbTheme.warning)
            }
            WorkspaceScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(result.catalogSkipped, id: \.path) { item in row(item.path, reason: item.reason.replacingOccurrences(of: "-", with: " ")) }
                    ForEach(result.comparison.skipped, id: \.candidate.path) { item in row(item.candidate.path, reason: item.reason.localizedDescription) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.padding(20).frame(width: 440, height: 320)
            .modifier(PopoverInitialFocusReset())
    }
    private func row(_ path: String, reason: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(URL(fileURLWithPath: path).lastPathComponent).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
            Text(reason).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
        }.help(path)
    }
}
