import EbbRuntime
import SwiftUI

struct ImageComparisonWorkspace: View {
    let result: ImageCatalogComparisonResult
    let rows: [ImageSimilarityComparison]
    @ObservedObject var choices: ImageSearchChoices
    let owner: ImageSearch
    let reveal: (String) -> Void
    private var selected: ImageSimilarityComparison? { rows.first { $0.candidate.path == choices.selectedPath } ?? rows.first }
    var body: some View {
        GeometryReader { geometry in
            let listWidth = choices.expanded ? 0.0 : floor(min(300, max(240, geometry.size.width * 0.27)))
            let detailWidth = max(0, geometry.size.width - listWidth - (choices.expanded ? 0 : 1))
            let cardWidth = max(0, floor((detailWidth - 56) / 2))
            HStack(spacing: 0) {
                if !choices.expanded {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack { Text("Closest first").font(.system(size: 16, weight: .semibold)); Spacer(); Text(rows.count.formatted()).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary) }
                        EbbSearchField(prompt: "Filter images", text: $choices.filter)
                        ImageCandidateList(rows: rows, resultID: result.id, choices: choices)
                    }.padding(16).frame(width: listWidth)
                    Divider()
                }
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Compare images").font(.system(size: 17, weight: .semibold))
                        Spacer(minLength: 8)
                        if choices.expanded { resizeButton.keyboardShortcut(.cancelAction) }
                        else { resizeButton }
                    }.frame(height: 24)
                    HStack(spacing: 16) {
                        ImageSearchPreviewCard(request: result.comparison.reference, role: "Reference", root: result.summary.root, cache: choices.previews, owner: owner, resultID: result.id, reveal: reveal)
                            .frame(width: cardWidth).id(result.id + result.comparison.reference.path)
                        if let selected {
                            ImageSearchPreviewCard(request: selected.candidate, role: "Comparison", root: result.summary.root, cache: choices.previews, owner: owner, resultID: result.id, reveal: reveal)
                                .frame(width: cardWidth).id(result.id + selected.candidate.path)
                        } else {
                            VStack(spacing: 10) {
                                Image(systemName: "photo.on.rectangle").font(.system(size: 28, weight: .light))
                                Text(choices.filter.isEmpty ? "No other images to compare" : "No images in this view").font(.system(size: 14, weight: .medium))
                                if !choices.filter.isEmpty { Button("Clear filter") { choices.filter = "" }.buttonStyle(.borderless) }
                            }.foregroundStyle(EbbTheme.secondary).frame(width: cardWidth).frame(maxHeight: .infinity)
                        }
                    }.frame(maxHeight: .infinity)
                }.padding(20).frame(width: detailWidth)
            }.frame(width: geometry.size.width, height: geometry.size.height)
                .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 16)).clipShape(RoundedRectangle(cornerRadius: 16))
        }.onExitCommand { choices.expanded = false }
    }
    private var resizeButton: some View {
        Button { choices.expanded.toggle() } label: {
            Image(systemName: choices.expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
        }.buttonStyle(.borderless)
            .help(choices.expanded ? "Show image list · Esc" : "Enlarge image comparison")
            .accessibilityLabel(choices.expanded ? "Show image list" : "Enlarge image comparison")
    }
}
