import EbbCore
import EbbRuntime
import SwiftUI

struct DuplicateComparisonWorkspace: View {
    let result: DuplicateResult
    let matches: [DuplicateGroup]
    @ObservedObject var choices: DuplicateChoices
    let reveal: (String) -> Void
    var canReview = false
    var reviewMatch: (DuplicateGroup) -> Void = { _ in }
    private var enlarged: Bool { choices.comparisonExpanded }
    var body: some View {
        let selected = matches.first { $0.id == choices.selectedGroupID } ?? matches.first
        let revision = choices.resultRevision
        GeometryReader { geometry in
        let detailWidth = max(0, geometry.size.width - (result.referencePath == nil ? 301 : 0))
        let contentWidth = max(0, detailWidth - 40)
        let previewWidth = max(0, (contentWidth - 41) / 2)
        let compact = !enlarged && geometry.size.height < 520
        let previewHeight = enlarged ? max(144, geometry.size.height - 154) : min(320, compact ? max(72, geometry.size.height - 384) : max(116, geometry.size.height - 398))
        HStack(spacing: 0) {
            if result.referencePath == nil {
            VStack(alignment: .leading, spacing: 14) {
                HStack { Text("Matching files").font(EbbTheme.heading); Spacer(); Text("\(matches.count.formatted())").foregroundStyle(EbbTheme.secondary) }.frame(height: 24)
                DuplicateResultControls(choices: choices)
                DuplicateMatchList(groups: matches, choices: choices)
            }.padding(.horizontal, 20).padding(.vertical, compact ? 16 : 20).frame(width: 300).background(EbbTheme.paper.opacity(0.5))
            Divider()
            }
            if let group = selected, let keeper = group.copyToKeep(preferred: choices.kept[group.id]), let other = choices.comparison(in: group) {
                let extraCount = group.copies.lazy.filter { $0.path != keeper.path }.count
                VStack(alignment: .leading, spacing: compact ? 10 : 14) {
                    HStack {
                        Text("\(group.copies.count.formatted()) identical copies").font(EbbTheme.heading)
                        Spacer()
                        if [keeper, other].contains(where: { $0.stamp == nil && DuplicatePreviewRequest.supports(path: $0.path) }) {
                            Text("Search again for previews").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                .lineLimit(1).help("Use the search button above to verify current copies before opening previews.")
                        }
                        Text("\(DiskFormat.bytes(group.size)) each").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        Button("Review \(extraCount.formatted()) \(extraCount == 1 ? "extra copy" : "extra copies")…") { reviewMatch(group) }
                            .disabled(!canReview).help("Review all extra copies of this match, including copies outside the comparison.")
                        comparisonSizeButton
                    }.frame(width: contentWidth, height: 24)
                    HStack(alignment: .top, spacing: 41) {
                        ForEach([keeper, other]) { copy in
                            let kept = copy.path == keeper.path
                            let request = DuplicatePreviewRequest(path: copy.path, logicalBytes: group.size, modified: copy.mtime,
                                resultTime: result.time, stamp: copy.stamp)
                            DuplicatePreviewCard(copy: copy, size: group.size, resultTime: result.time, kept: kept,
                                reveal: reveal, previewHeight: previewHeight, cache: choices.previews, root: result.root,
                                keep: kept ? nil : {
                                    if revision == choices.resultRevision { choices.keep(copy.path, in: group) }
                                })
                                .frame(width: previewWidth).id(request)
                        }
                    }.frame(width: contentWidth, height: previewHeight + 76)
                        .overlay { WorkspaceDivider(axis: .vertical).allowsHitTesting(false).accessibilityHidden(true) }
                    if !enlarged {
                    HStack {
                        Text("All copies").font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Text("Select an extra copy to compare.").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                    }.frame(width: contentWidth)
                    DuplicateFilesOutline(groups: [group], choices: choices, reveal: reveal, showsGroups: false, root: result.root)
                        .frame(width: contentWidth).frame(maxHeight: .infinity)
                    }
                }.padding(.horizontal, 20).padding(.vertical, compact ? 16 : 20).frame(width: detailWidth, height: geometry.size.height, alignment: .topLeading)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "line.3.horizontal.decrease.circle").font(.system(size: 30, weight: .light))
                    Text("No matches in this view").font(EbbTheme.heading)
                    Text("Try another type, name or location.").font(.system(size: 13))
                    Button("Show all matches") { choices.filter = ""; choices.category = .all }
                }.foregroundStyle(EbbTheme.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
            .modifier(StorageWorkspacePanel())
        }.onExitCommand { choices.comparisonExpanded = false }
    }

    @ViewBuilder private var comparisonSizeButton: some View {
        if enlarged { resizeButton.keyboardShortcut(.cancelAction) }
        else { resizeButton }
    }

    private var resizeButton: some View {
        Button { choices.comparisonExpanded.toggle() } label: { Image(systemName: enlarged ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
            .buttonStyle(.borderless).accessibilityLabel(enlarged ? "Show all copies" : "Enlarge comparison")
            .help(enlarged ? "Show all copies · Esc" : "Enlarge comparison")
    }
}
