import EbbCore
import SwiftUI

struct DuplicateComparisonWorkspace: View {
    let result: DuplicateResult
    let matches: [DuplicateGroup]
    @ObservedObject var choices: DuplicateChoices
    let reveal: (String) -> Void
    var canReview = false
    var reviewMatch: (DuplicateGroup) -> Void = { _ in }
    @State private var enlarged = false
    var body: some View {
        let selected = matches.first { $0.id == choices.selectedGroupID } ?? matches.first
        GeometryReader { geometry in
        let detailWidth = max(0, geometry.size.width - (result.referencePath == nil ? 301 : 0))
        let contentWidth = max(0, detailWidth - 40)
        let previewWidth = max(0, (contentWidth - 41) / 2)
        let previewHeight = enlarged ? max(100, geometry.size.height - 196) : min(220, max(100, geometry.size.height - 430))
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack { Text("Matching files").font(.system(size: 17, weight: .semibold)); Spacer(); Text("\(matches.count.formatted())").foregroundStyle(EbbTheme.secondary) }.frame(height: 24)
                DuplicateResultControls(choices: choices)
                DuplicateMatchList(groups: matches, choices: choices)
            }.padding(20).frame(width: 300).background(EbbTheme.paper.opacity(0.5))
                // Keep the native pane mounted while the search changes mode.
                // Removing a sibling here leaves the newly inserted comparison
                // with stale drawing until another layout interaction on macOS.
                .frame(width: result.referencePath == nil ? 300 : 0, alignment: .leading)
                .clipped().opacity(result.referencePath == nil ? 1 : 0)
                .allowsHitTesting(result.referencePath == nil)
                .accessibilityHidden(result.referencePath != nil)
            Divider().frame(width: result.referencePath == nil ? 1 : 0)
                .opacity(result.referencePath == nil ? 1 : 0)
            if let group = selected, let keeper = group.copyToKeep(preferred: choices.kept[group.id]), let other = choices.comparison(in: group) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("\(group.copies.count.formatted()) identical copies").font(.system(size: 17, weight: .semibold))
                        Spacer()
                        Text("\(DiskFormat.bytes(group.size)) each").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        Button("Review match…") { reviewMatch(group) }
                            .disabled(!canReview).help("Review only the extra copies of this matching file")
                            .accessibilityLabel("Review this match")
                        comparisonSizeButton
                    }.frame(width: contentWidth, height: 24)
                    HStack(alignment: .top, spacing: 20) {
                        DuplicatePreviewCard(copy: keeper, size: group.size, resultTime: result.time, kept: true, reveal: reveal, previewHeight: previewHeight, cache: choices.previews).frame(width: previewWidth).id(result.time + keeper.path)
                        Divider()
                        DuplicatePreviewCard(copy: other, size: group.size, resultTime: result.time, kept: false, reveal: reveal, previewHeight: previewHeight, cache: choices.previews).frame(width: previewWidth).id(result.time + other.path)
                    }.frame(width: contentWidth, height: enlarged ? max(220, geometry.size.height - 79) : previewHeight + 120)
                    if !enlarged {
                    HStack {
                        Text("All copies").font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Text("Select a row to compare. Choose which copy to keep.").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                    }.frame(width: contentWidth)
                    DuplicateFilesOutline(groups: [group], choices: choices, reveal: reveal, showsGroups: false)
                        .frame(width: contentWidth).frame(maxHeight: .infinity)
                    }
                }.padding(20).frame(width: detailWidth, height: geometry.size.height, alignment: .topLeading)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "line.3.horizontal.decrease.circle").font(.system(size: 30, weight: .light))
                    Text("No matches in this view").font(.system(size: 17, weight: .semibold))
                    Text("Try another type, name or location.").font(.system(size: 13))
                    Button("Show all matches") { choices.filter = ""; choices.category = .all }
                }.foregroundStyle(EbbTheme.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
            .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 16)).clipShape(RoundedRectangle(cornerRadius: 16))
        }.onExitCommand { enlarged = false }
    }

    @ViewBuilder private var comparisonSizeButton: some View {
        if enlarged { resizeButton.keyboardShortcut(.cancelAction) }
        else { resizeButton }
    }

    private var resizeButton: some View {
        Button { enlarged.toggle() } label: { Image(systemName: enlarged ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
            .buttonStyle(.borderless).accessibilityLabel(enlarged ? "Show all copies" : "Enlarge comparison")
            .help(enlarged ? "Show all copies · Esc" : "Enlarge comparison")
    }
}
