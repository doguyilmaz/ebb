import EbbCore
import EbbRuntime
import SwiftUI

struct DuplicateComparisonWorkspace: View {
    let result: DuplicateResult
    let matches: [DuplicateGroup]
    @ObservedObject var choices: DuplicateChoices
    let reveal: (String) -> Void
    var canReview = false
    var canChangeReviewScope = true
    var updatingMatches = false
    var filterHits: [String: DuplicateFilterHit] = [:]
    @ObservedObject var scanDetails = ScanDetailsPresentation()
    var supportsCopyReview = false
    var reviewMatch: (DuplicateGroup) -> Void = { _ in }
    @State private var location: DuplicateLocationSheet.Selection?
    private var enlarged: Bool { choices.comparisonExpanded }
    private let railWidth: CGFloat = 300
    private let headingHeight: CGFloat = 24

    var body: some View {
        let selectedIndex = choices.visibleMatchIndex(in: matches)
        let selected = selectedIndex.map { matches[$0] }
        let filterHit = selected.flatMap { filterHits[$0.id] }
        let revision = choices.resultRevision
        GeometryReader { geometry in
        let detailWidth = max(0, geometry.size.width - (enlarged ? 0 : railWidth + 1))
        let contentWidth = max(0, detailWidth - 40)
        let previewWidth = max(0, (contentWidth - 41) / 2)
        let inset: CGFloat = 16
        let spacing: CGFloat = 10
        HStack(spacing: 0) {
            if !enlarged {
                resultRail
                    .padding(.horizontal, 20).padding(.vertical, inset)
                    .frame(width: railWidth, height: geometry.size.height, alignment: .topLeading)
                    .background(EbbTheme.paper.opacity(0.5))
                Divider()
            }
            if let selectedIndex, let group = selected, let pair = choices.comparisonPair(in: group, filterHit: filterHit) {
                let extraCount = pair.extraCount
                let keeper = pair.kept
                let other = pair.compared
                let left = choices.leftCopies[group.id] ?? []
                let matchSkipped = choices.skippedGroups.contains(group.id)
                let needsSearch = choices.previewChangedMatches.contains(group.id)
                let copyList = DuplicateCopyListFilter(scope: choices.comparisonCopyScope, keeper: keeper.path,
                                                       leftInPlace: left, matchSkipped: matchSkipped)
                let reviewCount = copyList.reviewCount(total: group.copies.count)
                let copies = [keeper, other]
                let hasPreview = copies.contains(where: DuplicatePreviewCard.offersPreview)
                let showLocations = enlarged && !hasPreview
                let showsOutline = !enlarged || !hasPreview
                let canOpenExpandedCopies = enlarged && hasPreview
                let showsExpandedCopies = canOpenExpandedCopies && choices.showingExpandedCopies
                let identityHeight: CGFloat = showLocations ? 158 : 99
                let fixedHeight = 2 * inset + headingHeight + spacing + identityHeight + spacing + 20 + (showsOutline ? 8 : 0)
                let rowHeight = DuplicateFilesOutline.comparisonRowHeight
                let readingHeight = min(3 * rowHeight, max(2 * rowHeight, geometry.size.height / 3))
                let minimumRowsHeight = showsOutline ? readingHeight + DuplicateFilesOutline.comparisonBottomInset : 0
                let usablePreviewHeight = geometry.size.height - fixedHeight - spacing - minimumRowsHeight
                let previewHeight: CGFloat = enlarged ? max(72, usablePreviewHeight) : min(320, max(72, usablePreviewHeight))
                let availableRowsHeight = max(0, geometry.size.height - fixedHeight - (hasPreview ? spacing + previewHeight : 0))
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("\(group.copies.count.formatted()) \(needsSearch ? "recorded" : "identical") copies")
                            .font(EbbTheme.heading).lineLimit(1)
                        if enlarged && matches.count > 1 {
                            DuplicateComparisonNavigation(subject: .match, position: selectedIndex + 1,
                                count: matches.count, isAvailable: !updatingMatches) { forward in
                                    let destination = selectedIndex + (forward ? 1 : -1)
                                    if revision == choices.resultRevision, matches.indices.contains(destination) {
                                        choices.focus(matches[destination])
                                    }
                                }
                        }
                        Spacer()
                        if copies.contains(where: { $0.stamp == nil && DuplicatePreviewRequest.supports(path: $0.path) }) {
                            Text("Search again for previews").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                .lineLimit(1).help("Use the search button above to verify current copies before opening previews.")
                        }
                        let recoverable = reviewCount > 0 ? group.extraBytes(keeping: choices.kept[group.id], leaving: left) : nil
                        matchSizes(fileBytes: group.size, recoverable: recoverable)
                        let reviewTitle = reviewCount == 0 ? "No copies to review"
                            : "Review \(reviewCount.formatted()) \(reviewCount == 1 ? "extra copy" : "extra copies")…"
                        Button(reviewTitle) { reviewMatch(group) }
                            .disabled(!canReview || reviewCount == 0)
                            .help(needsSearch ? "Search again to verify this match before review."
                                  : matchSkipped ? "Include this match first to review its extra copies."
                                  : "Review the selected extra copies in this match, including selections outside the comparison.")
                        comparisonSizeButton(closesCopiesFirst: showsExpandedCopies)
                    }.frame(width: contentWidth, height: headingHeight)
                    HStack(alignment: .top, spacing: 41) {
                        ForEach(copies) { copy in
                            let kept = copy.path == keeper.path
                            let disposition = DuplicateCopyDisposition(isKeeper: kept, leftInPlace: left.contains(copy.path),
                                                                       matchSkipped: matchSkipped)
                            DuplicateComparisonCopy(copy: copy, root: result.root, disposition: disposition,
                                comparedWith: copy.path == keeper.path ? other.path : keeper.path,
                                showsFullLocation: showLocations, compactActions: previewWidth < 260,
                                review: supportsCopyReview && !kept && !matchSkipped ? reviewBinding(copy.path, in: group, revision: revision) : nil,
                                canChangeReview: canChangeReviewScope && !needsSearch, reveal: reveal, showLocation: {
                                    if revision == choices.resultRevision {
                                        location = .init(path: copy.path, title: kept ? "Kept copy" : "Comparison copy")
                                    }
                                }) {
                                    if revision == choices.resultRevision { choices.keep(copy.path, in: group, filterHit: filterHit) }
                                }.frame(width: previewWidth)
                        }
                    }.frame(width: contentWidth, height: identityHeight, alignment: .topLeading)
                        .overlay { WorkspaceDivider(axis: .vertical) }
                        .padding(.top, spacing)
                    HStack(spacing: 12) {
                        if !showsOutline && canOpenExpandedCopies {
                            expandedCopiesButton(showing: showsExpandedCopies)
                        }
                        if showsOutline || showsExpandedCopies {
                            copyScopeMenu(total: group.copies.count, inReview: reviewCount)
                        }
                        Spacer()
                        if let filterPath = filterHit?.comparisonPath(keeping: keeper.path), filterPath != other.path {
                            Button("Compare filter match") { choices.followFilter(in: group, revision: revision, filterHit: filterHit) }
                                .buttonStyle(.borderless).font(EbbTheme.caption).foregroundStyle(EbbTheme.tide)
                                .fixedSize().disabled(updatingMatches).help(filterPath)
                                .accessibilityIdentifier("duplicates.compare-filter-match")
                        }
                        DuplicateReviewToggle(choices: choices, group: group, enabled: canChangeReviewScope)
                        if extraCount > 1 {
                            DuplicateComparisonNavigation(subject: .extraCopy, position: pair.position, count: pair.extraCount) { forward in
                                choices.stepComparison(in: group, forward: forward, revision: revision, filterHit: filterHit)
                            }
                        }
                    }.frame(width: contentWidth, height: 20).padding(.top, spacing)
                    if showsOutline {
                        copiesOutline(group, compared: other.path, filter: copyList, reviewCount: reviewCount)
                            .frame(width: contentWidth, height: availableRowsHeight).padding(.top, 8)
                    }
                    if hasPreview {
                        ZStack {
                            DuplicateComparisonPreviews(keeper: keeper, compared: other, bytes: group.size, resultTime: result.time,
                                width: previewWidth, height: previewHeight, cache: choices.previews,
                                fileChanged: { choices.markPreviewChanged(in: group, revision: revision) })
                                .id(revision)
                                .opacity(showsExpandedCopies ? 0 : 1)
                                .allowsHitTesting(!showsExpandedCopies)
                                .disabled(showsExpandedCopies)
                                .accessibilityHidden(showsExpandedCopies)
                            if showsExpandedCopies {
                                copiesOutline(group, compared: other.path, filter: copyList, reviewCount: reviewCount, revealOnMount: true)
                                    .frame(width: contentWidth, height: previewHeight)
                            }
                        }.frame(width: contentWidth, height: previewHeight).padding(.top, spacing)
                    }
                }.padding(.horizontal, 20).padding(.vertical, inset).frame(width: detailWidth, height: geometry.size.height, alignment: .topLeading)
            } else {
                VStack(spacing: 12) {
                    if updatingMatches {
                        ProgressView().controlSize(.small)
                        Text("Updating matches…").font(EbbTheme.heading)
                    } else {
                        Image(systemName: "line.3.horizontal.decrease.circle").font(.system(size: 30, weight: .light))
                        Text("No matches in this view").font(EbbTheme.heading)
                        Text("Try another type, name or location.").font(.system(size: 13))
                        Button("Show all matches") { choices.filter = ""; choices.category = .all }
                    }
                }.foregroundStyle(EbbTheme.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
            .modifier(StorageWorkspacePanel())
        }.sheet(item: $location) { value in
            DuplicateLocationSheet(selection: value) { location = nil }
        }
    }

    private func matchSizes(fileBytes: UInt64, recoverable: UInt64?) -> some View {
        let estimate = recoverable == 0 ? "No estimated savings" : "Est. \(DiskFormat.bytes(recoverable ?? 0)) for this match"
        return VStack(alignment: .trailing, spacing: 0) {
            Text("\(DiskFormat.bytes(fileBytes)) each").foregroundStyle(EbbTheme.secondary)
            Text(estimate).fontWeight(.medium).foregroundStyle(EbbTheme.ink)
                .opacity(recoverable == nil ? 0 : 1).accessibilityHidden(recoverable == nil)
        }
        .font(.system(size: 12)).monospacedDigit().fixedSize()
        .accessibilityElement(children: .combine)
        .help("Estimated recoverable space from the extra copies selected in this match. Files in Trash still use space.")
    }

    func reviewBinding(_ path: String, in group: DuplicateGroup, revision: Int) -> Binding<Bool> {
        Binding(get: {
            !(choices.leftCopies[group.id]?.contains(path) ?? false)
        }, set: { included in
            if supportsCopyReview && canChangeReviewScope { choices.includeCopy(included, path: path, in: group, revision: revision) }
        })
    }

    private func copyScopeMenu(total: Int, inReview: Int) -> some View {
        let selected = choices.comparisonCopyScope
        func count(for scope: DuplicateCopyListScope) -> Int {
            switch scope {
            case .all: total
            case .inReview: inReview
            case .staying: total - inReview
            }
        }
        return Menu {
            ForEach(DuplicateCopyListScope.allCases, id: \.self) { scope in
                Button { choices.comparisonCopyScope = scope } label: {
                    let title = "\(scope.title) · \(count(for: scope).formatted())"
                    if selected == scope { Label(title, systemImage: "checkmark") }
                    else { Text(title) }
                }
            }
        } label: {
            Text(selected == .all ? selected.title : "\(selected.title) · \(count(for: selected).formatted())")
                .font(EbbTheme.body.weight(.semibold)).monospacedDigit()
        }
        .menuStyle(.borderlessButton).fixedSize()
        .help("Show all copies, the copies included in review, or the copies staying in place.")
        .accessibilityLabel("Copies shown")
        .accessibilityValue("\(selected.title), \(count(for: selected).formatted())")
        .accessibilityIdentifier("duplicates.copy-scope")
    }

    private func copiesOutline(_ group: DuplicateGroup, compared: String, filter: DuplicateCopyListFilter,
                               reviewCount: Int, revealOnMount: Bool = false) -> some View {
        DuplicateFilesOutline(groups: [group], choices: choices, reveal: reveal, showsGroups: false,
            revealComparisonOnMount: revealOnMount, comparisonCardPath: compared, root: result.root, filterHits: filterHits,
            supportsCopyReview: supportsCopyReview, canChangeCopyReview: canChangeReviewScope,
            copyListFilter: filter.scope == .all ? nil : filter)
        .overlay {
            if filter.scope == .inReview && reviewCount == 0 {
                Text("No copies in review").font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
            }
        }
    }

    @ViewBuilder private var resultRail: some View {
        if let path = result.referencePath {
            let name = (path as NSString).lastPathComponent
            VStack(alignment: .leading, spacing: 14) {
                Text("Reference file").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                    .frame(height: headingHeight)
                WorkspaceScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Label(name, systemImage: DuplicateFileCategory.category(path: path).symbol)
                            .font(EbbTheme.body.weight(.semibold)).lineLimit(2)
                            .truncationMode(.middle).help(path)
                        PathDetailLocation(path: path)
                        Button { reveal(path) } label: { Label("Show in Finder", systemImage: "arrow.up.forward.square") }
                            .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Matching files").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text(matches.count.formatted()).foregroundStyle(EbbTheme.secondary)
                }.frame(height: headingHeight)
                DuplicateResultControls(choices: choices)
                DuplicateMatchList(groups: matches, choices: choices, filterHits: filterHits, root: result.root)
            }
        }
    }

    @ViewBuilder private func comparisonSizeButton(closesCopiesFirst: Bool) -> some View {
        if enlarged && !closesCopiesFirst && location == nil && !scanDetails.isShown { resizeButton.keyboardShortcut(.cancelAction) }
        else { resizeButton }
    }

    @ViewBuilder private func expandedCopiesButton(showing: Bool) -> some View {
        let openTitle = choices.comparisonCopyScope == .all ? "Show all copies" : "Show copies"
        let button = Button {
            choices.showingExpandedCopies.toggle()
        } label: {
            Label(showing ? "Back to previews" : openTitle, systemImage: showing ? "chevron.left" : "list.bullet")
        }
        .buttonStyle(.borderless).font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.tide)
        .accessibilityIdentifier("duplicates.expanded-copies")
        if showing && location == nil && !scanDetails.isShown { button.keyboardShortcut(.cancelAction) }
        else { button }
    }

    private var resizeButton: some View {
        Button { choices.comparisonExpanded.toggle() } label: { Image(systemName: enlarged ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
            .buttonStyle(.borderless).accessibilityLabel(enlarged ? "Restore comparison layout" : "Enlarge comparison")
            .help(enlarged ? "Restore comparison layout · Esc" : "Enlarge comparison")
    }
}
