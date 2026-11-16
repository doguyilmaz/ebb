import EbbCore
import SwiftUI

struct DuplicateComparisonWorkspace: View {
    let result: DuplicateResult
    @ObservedObject var choices: DuplicateChoices
    let reveal: (String) -> Void
    @State private var enlarged = false
    private var matches: [DuplicateGroup] {
        if choices.filter.isEmpty { return result.groups }
        return result.groups.filter { group in group.copies.contains { $0.path.localizedCaseInsensitiveContains(choices.filter) } }
    }
    var body: some View {
        let matches = matches
        let selected = matches.first { $0.id == choices.selectedGroupID } ?? matches.first
        GeometryReader { geometry in
        let previewHeight = enlarged ? max(100, geometry.size.height - 196) : min(220, max(100, geometry.size.height - 430))
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack { Text("Matching files").font(.system(size: 17, weight: .semibold)); Spacer(); Text("\(matches.count.formatted())").foregroundStyle(EbbTheme.secondary) }
                EbbSearchField(prompt: "Find a name or location", text: $choices.filter)
                DuplicateMatchList(groups: matches, choices: choices)
            }.padding(18).frame(width: 300).background(EbbTheme.paper.opacity(0.5))
            Divider()
            if let group = selected, let keeper = group.copyToKeep(preferred: choices.kept[group.id]), let other = choices.comparison(in: group) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(group.copies.count.formatted()) identical copies").font(.system(size: 17, weight: .semibold))
                        Spacer()
                        Text("\(DiskFormat.bytes(group.size)) each").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        comparisonSizeButton
                    }
                    HStack(alignment: .top, spacing: 20) {
                        DuplicatePreviewCard(copy: keeper, size: group.size, resultTime: result.time, kept: true, reveal: reveal, previewHeight: previewHeight, cache: choices.previews).id(result.time + keeper.path)
                        Divider()
                        DuplicatePreviewCard(copy: other, size: group.size, resultTime: result.time, kept: false, reveal: reveal, previewHeight: previewHeight, cache: choices.previews).id(result.time + other.path)
                    }.frame(height: enlarged ? max(220, geometry.size.height - 79) : previewHeight + 120)
                    if !enlarged {
                    HStack {
                        Text("All copies").font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Text("Select a row to compare. Choose which copy to keep.").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                    }
                    DuplicateFilesOutline(groups: [group], choices: choices, reveal: reveal, showsGroups: false)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                Text("No matching files. Try another name or location.").foregroundStyle(EbbTheme.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 16)).clipShape(RoundedRectangle(cornerRadius: 16))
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
