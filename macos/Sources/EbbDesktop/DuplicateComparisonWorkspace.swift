import EbbCore
import EbbRuntime
import SwiftUI

private struct CopyFinderAnchor: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct DuplicateComparisonWorkspace: View {
    let result: DuplicateResult
    let matches: [DuplicateGroup]
    @ObservedObject var choices: DuplicateChoices
    let reveal: ((String) -> Void)?
    var canReview = false
    var canChangeReviewScope = true
    var updatingMatches = false
    var filterHits: [String: DuplicateFilterHit] = [:]
    @ObservedObject var scanDetails = ScanDetailsPresentation()
    var supportsCopyReview = false
    var reviewMatch: (DuplicateGroup) -> Void = { _ in }
    @State var finderGroupID: String? = nil
    @State private var fileDetails: DuplicateFileDetailsSheet.Selection?
    private var enlarged: Bool { choices.comparisonExpanded }
    private let railWidth: CGFloat = 300
    private let headingHeight = DuplicateMatchReadoutView.height

    var body: some View {
        let selectedIndex = choices.visibleMatchIndex(in: matches)
        let selected = selectedIndex.map { matches[$0] }
        let filterHit = selected.flatMap { filterHits[$0.id] }
        let revision = choices.resultRevision
        let showsFinder = finderGroupID != nil && finderGroupID == selected?.id && !updatingMatches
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
            if let selectedIndex, let group = selected, choices.needsLocationCheck(for: group) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Check file locations").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                        matchNavigation(at: selectedIndex, revision: revision)
                        Spacer()
                        comparisonSizeButton(closesCopiesFirst: false)
                    }
                    DuplicatePathInspection(group: group, reveal: reveal,
                        skipped: choices.skippedGroups.contains(group.id),
                        canSkip: canChangeReviewScope && !updatingMatches) {
                            choices.include(false, group: group, revision: revision)
                        }.id(group.id)
                }.padding(.horizontal, 20).padding(.vertical, inset)
                    .frame(width: detailWidth, height: geometry.size.height, alignment: .topLeading)
            } else if let selectedIndex, let group = selected, let pair = choices.comparisonPair(in: group, filterHit: filterHit) {
                let keeper = pair.kept
                let other = pair.compared
                let left = choices.leftCopies[group.id] ?? []
                let matchSkipped = choices.skippedGroups.contains(group.id)
                let needsSearch = choices.previewChangedMatches.contains(group.id)
                let comparedDisposition = DuplicateCopyDisposition(isKeeper: false, leftInPlace: left.contains(other.path),
                                                                   matchSkipped: matchSkipped)
                let copyList = DuplicateCopyListFilter(scope: choices.comparisonCopyScope, keeper: keeper.path,
                                                       leftInPlace: left, matchSkipped: matchSkipped)
                let reviewCount = copyList.reviewCount(total: group.copies.count)
                let keptPreview = DuplicateComparisonPreview(keeper, bytes: group.size, resultTime: result.time)
                let comparedPreview = DuplicateComparisonPreview(other, bytes: group.size, resultTime: result.time)
                let restrictions = [keptPreview.restriction, comparedPreview.restriction]
                let hasPreview = restrictions.contains(nil)
                let showLocations = enlarged && !hasPreview
                let showsOutline = (!enlarged || !hasPreview) && (group.copies.count > 2 || !hasPreview)
                let canOpenExpandedCopies = enlarged && hasPreview
                let showsExpandedCopies = canOpenExpandedCopies && choices.showingExpandedCopies
                let compactTools = contentWidth < 680
                let stackedTools = showsOutline && contentWidth < 570
                let toolbarHeight: CGFloat = stackedTools ? 46 : 20
                let identityHeight: CGFloat = showLocations ? 158 : 99
                let fixedHeight = 2 * inset + headingHeight + spacing + identityHeight + spacing + toolbarHeight + (showsOutline ? 8 : 0)
                let rowHeight = DuplicateFilesOutline.comparisonRowHeight
                let readingHeight = min(3 * rowHeight, max(2 * rowHeight, geometry.size.height / 3))
                let minimumRowsHeight = showsOutline ? readingHeight + DuplicateFilesOutline.comparisonBottomInset : 0
                let usablePreviewHeight = geometry.size.height - fixedHeight - spacing - minimumRowsHeight
                let previewHeight: CGFloat = enlarged ? max(72, usablePreviewHeight) : min(320, max(72, usablePreviewHeight))
                let availableRowsHeight = max(0, geometry.size.height - fixedHeight - (hasPreview ? spacing + previewHeight : 0))
                let matchTitle = "\(group.copies.count.formatted()) \(needsSearch ? "recorded" : "identical") copies"
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(stackedTools && !needsSearch ? "\(group.copies.count.formatted()) copies" : matchTitle)
                            .font(EbbTheme.heading).lineLimit(1)
                            .accessibilityLabel(matchTitle).accessibilityAddTraits(.isHeader)
                        matchNavigation(at: selectedIndex, revision: revision)
                        Spacer()
                        if restrictions.contains(.unverified) {
                            Text("Search again for previews").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                .lineLimit(1).help("Use the search button above to verify current copies before opening previews.")
                        }
                        if restrictions.contains(.tooLarge) {
                            Text("Preview limit: \(DuplicatePreviewRequest.maximumBytes / 1_048_576) MiB")
                                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                                .help("Compare the file details below or show a copy in Finder.")
                        } else if restrictions.contains(.emptyFile) {
                            Text("Empty files").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        }
                        let recoverable = reviewCount > 0 ? choices.comparisonSavings(in: group) : nil
                        DuplicateMatchReadout(fileBytes: group.size, recoverable: recoverable)
                            .frame(width: DuplicateMatchReadoutView.width, height: headingHeight)
                        let reviewTitle = reviewCount == 0 ? "No copies selected"
                            : "Remove \(reviewCount.formatted()) \(reviewCount == 1 ? "extra copy" : "extra copies")…"
                        let reviewButtonTitle = stackedTools && reviewCount > 1 ? "Remove \(reviewCount.formatted()) copies…" : reviewTitle
                        Button { reviewMatch(group) } label: {
                            Text(reviewButtonTitle).monospacedDigit().lineLimit(1).fixedSize(horizontal: true, vertical: false)
                                .frame(minWidth: stackedTools ? 132 : 150)
                        }
                            .accessibilityLabel(reviewTitle)
                            .disabled(!canReview || reviewCount == 0)
                            .help(needsSearch ? "Search again to verify this match first."
                                  : matchSkipped ? "Include this match first to remove its extra copies."
                                  : "See what happens to the selected extra copies in this match. Nothing changes until you confirm.")
                        comparisonSizeButton(closesCopiesFirst: showsExpandedCopies)
                    }.frame(width: contentWidth, height: headingHeight)
                    HStack(alignment: .top, spacing: 41) {
                        ForEach(0..<2, id: \.self) { column in
                            let kept = column == 0
                            let copy = kept ? keeper : other
                            DuplicateComparisonCopy(copy: copy, root: result.root, disposition: kept ? .keeper : comparedDisposition,
                                comparedWith: kept ? other.path : keeper.path,
                                showsFullLocation: showLocations, compactActions: previewWidth < 260,
                                review: supportsCopyReview && !kept && !matchSkipped ? reviewBinding(copy.path, in: group, revision: revision) : nil,
                                canChangeReview: canChangeReviewScope && !needsSearch, reveal: reveal, showDetails: {
                                    if revision == choices.resultRevision {
                                        choices.focus(group)
                                        fileDetails = .init(group: group, left: keeper, right: other, revision: revision,
                                                            filter: choices.resultFilter, filterHit: filterHit)
                                    }
                                }) {
                                    if revision == choices.resultRevision { choices.keep(copy.path, in: group, filterHit: filterHit) }
                                }.frame(width: previewWidth)
                        }
                    }.frame(width: contentWidth, height: identityHeight, alignment: .topLeading)
                        .overlay { WorkspaceDivider(axis: .vertical) }
                        .padding(.top, spacing)
                    VStack(alignment: .leading, spacing: 6) {
                        if stackedTools {
                            copyListControls(group, compared: other.path, list: copyList, reviewCount: reviewCount,
                                             compact: false, revision: revision, filterHit: filterHit)
                                .frame(height: 20)
                        }
                        HStack(spacing: compactTools ? 8 : 12) {
                            if canOpenExpandedCopies { expandedCopiesButton(showing: showsExpandedCopies) }
                            if showsOutline && !stackedTools {
                                copyListControls(group, compared: other.path, list: copyList, reviewCount: reviewCount,
                                                 compact: compactTools, revision: revision, filterHit: filterHit)
                            }
                            Spacer(minLength: 0)
                            comparisonControls(group, pair: pair, compact: compactTools, revision: revision, filterHit: filterHit)
                        }.frame(height: 20)
                    }.frame(width: contentWidth, height: toolbarHeight, alignment: .topLeading).padding(.top, spacing)
                    if showsOutline {
                        copiesOutline(group, compared: other.path, filter: copyList, reviewCount: reviewCount)
                            .frame(width: contentWidth, height: availableRowsHeight).padding(.top, 8)
                    }
                    if hasPreview {
                        ZStack {
                            DuplicateComparisonPreviews(keeper: keptPreview, compared: comparedPreview,
                                width: previewWidth, height: previewHeight, cache: choices.previews,
                                fileChanged: { choices.markPreviewChanged(in: group, revision: revision) })
                                .id(revision)
                                .opacity(showsExpandedCopies ? 0 : 1)
                                .allowsHitTesting(!showsExpandedCopies)
                                .disabled(showsExpandedCopies)
                                .accessibilityHidden(showsExpandedCopies)
                            if showsExpandedCopies {
                                VStack(alignment: .leading, spacing: 6) {
                                    copyListControls(group, compared: other.path, list: copyList, reviewCount: reviewCount,
                                                     compact: false, revision: revision, filterHit: filterHit)
                                    copiesOutline(group, compared: other.path, filter: copyList, reviewCount: reviewCount, revealOnMount: true)
                                }.frame(width: contentWidth, height: previewHeight)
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
            .disabled(showsFinder)
            .accessibilityHidden(showsFinder)
            .overlayPreferenceValue(CopyFinderAnchor.self) { anchor in
                if showsFinder, let anchor, let group = selected,
                   let pair = choices.comparisonPair(in: group, filterHit: filterHit),
                   let keeper = choices.copyOffset(of: pair.kept.path, in: group) {
                    GeometryReader { bounds in
                        let button = bounds[anchor]
                        let width = min(384, max(1, bounds.size.width - 16))
                        let height = min(308, max(1, bounds.size.height - 16))
                        let x = min(max(8, button.maxX - width), bounds.size.width - width - 8)
                        let below = button.maxY + 6
                        let y = below + height <= bounds.size.height - 8 ? below : max(8, button.minY - height - 6)
                        Color.clear.contentShape(Rectangle()).onTapGesture { finderGroupID = nil }
                            .accessibilityHidden(true)
                        DuplicateCopyFinder(group: group, keeper: keeper, position: pair.position, root: result.root, choose: { path in
                            guard finderGroupID == group.id, !updatingMatches, choices.resultRevision == revision,
                                  choices.visibleMatchIndex(in: matches).map({ matches[$0].id == group.id }) == true else { return }
                            choices.chooseComparison(path, in: group, revision: revision)
                            finderGroupID = nil
                        }, close: { finderGroupID = nil })
                        .frame(width: width, height: height)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(EbbTheme.secondary.opacity(0.3)))
                        .shadow(color: .black.opacity(0.16), radius: 8, y: 3)
                        .offset(x: x, y: y)
                    }
                }
            }
        }.sheet(item: $fileDetails) { selection in
            DuplicateFileDetailsSheet(selection: selection, choices: choices,
                                      canEditDraft: canChangeReviewScope && !updatingMatches,
                                      supportsCopyReview: supportsCopyReview) { fileDetails = nil }
        }
        .onChange(of: choices.resultRevision) { _ in
            fileDetails = nil
            finderGroupID = nil
        }
        .onChange(of: selected?.id) { _ in finderGroupID = nil }
        .onChange(of: updatingMatches) { if $0 { finderGroupID = nil } }
        .onDisappear { finderGroupID = nil }
        .onChange(of: choices.previewChangedMatches) { changed in
            if let fileDetails, changed.contains(fileDetails.id) { self.fileDetails = nil }
        }
    }

    func reviewBinding(_ path: String, in group: DuplicateGroup, revision: Int) -> Binding<Bool> {
        Binding(get: {
            !(choices.leftCopies[group.id]?.contains(path) ?? false)
        }, set: { included in
            if supportsCopyReview && canChangeReviewScope { choices.includeCopy(included, path: path, in: group, revision: revision) }
        })
    }

    @ViewBuilder private func matchNavigation(at selectedIndex: Int, revision: Int) -> some View {
        if enlarged && matches.count > 1 {
            DuplicateComparisonNavigation(subject: .match, position: selectedIndex + 1,
                count: matches.count, isAvailable: !updatingMatches) { forward in
                    let destination = selectedIndex + (forward ? 1 : -1)
                    if revision == choices.resultRevision, matches.indices.contains(destination) {
                        choices.focus(matches[destination])
                    }
                }
        }
    }

    private func copyListControls(_ group: DuplicateGroup, compared: String, list: DuplicateCopyListFilter, reviewCount: Int,
                                  compact: Bool, revision: Int, filterHit: DuplicateFilterHit?) -> some View {
        HStack(spacing: compact ? 8 : 12) {
            DuplicateCopyScopePicker(selection: $choices.comparisonCopyScope, total: group.copies.count, inReview: reviewCount)
            if !list.contains(compared) {
                locateComparedCopy(compact: compact, group: group, revision: revision, filterHit: filterHit)
            }
        }
    }

    @ViewBuilder private func comparisonControls(_ group: DuplicateGroup, pair: DuplicateComparisonPair,
                                                  compact: Bool, revision: Int, filterHit: DuplicateFilterHit?) -> some View {
        if let path = filterHit?.comparisonPath(keeping: pair.kept.path), path != pair.compared.path {
            Button {
                choices.followFilter(in: group, revision: revision, filterHit: filterHit)
            } label: {
                if compact {
                    Image(systemName: "line.3.horizontal.decrease.circle").frame(width: 22, height: 20)
                } else {
                    Text("Compare filter match")
                }
            }
            .buttonStyle(.borderless).font(EbbTheme.caption).foregroundStyle(EbbTheme.tide)
            .fixedSize().disabled(updatingMatches).help("Compare filter match · " + path)
            .accessibilityLabel("Compare filter match")
            .accessibilityIdentifier("duplicates.compare-filter-match")
        }
        DuplicateReviewToggle(choices: choices, group: group, enabled: canChangeReviewScope, compact: compact)
        if pair.extraCount > 1 {
            DuplicateComparisonNavigation(subject: .extraCopy, position: pair.position, count: pair.extraCount,
                                          isAvailable: !updatingMatches, compactCounter: compact && pair.extraCount >= 1000,
                                          find: { finderGroupID = group.id }) { forward in
                choices.stepComparison(in: group, forward: forward, revision: revision, filterHit: filterHit)
            }
            .background {
                if finderGroupID == group.id {
                    Color.clear.anchorPreference(key: CopyFinderAnchor.self, value: .bounds) { $0 }
                }
            }
            .onChange(of: pair.kept.path) { _ in finderGroupID = nil }
            .onDisappear { finderGroupID = nil }
            .onChange(of: choices.resultFilter) { _ in finderGroupID = nil }
        }
    }

    private func locateComparedCopy(compact: Bool, group: DuplicateGroup, revision: Int,
                                    filterHit: DuplicateFilterHit?) -> some View {
        Button {
            choices.locateComparisonInAllCopies(in: group, revision: revision, filterHit: filterHit)
        } label: {
            if compact {
                Text("Locate").lineLimit(1)
            } else {
                Label("Locate copy", systemImage: "scope")
            }
        }
        .buttonStyle(.borderless).font(EbbTheme.caption).foregroundStyle(EbbTheme.tide)
        .fixedSize().disabled(updatingMatches)
        .accessibilityLabel("Locate compared copy in All copies")
        .accessibilityIdentifier("duplicates.locate-compared-copy")
        .help("The compared copy is outside the current list. Show it in All copies.")
    }

    private func copiesOutline(_ group: DuplicateGroup, compared: String, filter: DuplicateCopyListFilter,
                               reviewCount: Int, revealOnMount: Bool = false) -> some View {
        DuplicateFilesOutline(groups: [group], choices: choices, reveal: reveal, showsGroups: false,
            revealComparisonOnMount: revealOnMount, comparisonCardPath: compared, root: result.root, filterHits: filterHits,
            supportsCopyReview: supportsCopyReview, canChangeCopyReview: canChangeReviewScope, canChangeKeeper: canChangeReviewScope,
            copyListFilter: filter.scope == .all ? nil : filter)
        .overlay {
            if filter.scope == .inReview && reviewCount == 0 {
                Text("No copies to remove").font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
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
                        if let group = result.groups.first, let original = group.copies.first,
                           original.path.utf8.elementsEqual(path.utf8) {
                            let keeper = choices.kept[group.id] ?? original.path
                            if keeper.utf8.elementsEqual(path.utf8) || choices.skippedGroups.contains(group.id) ||
                                choices.leftCopies[group.id]?.contains(path) == true {
                                Label("This file stays in place", systemImage: "checkmark.circle")
                                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                            } else {
                                Label("Selected for Trash review", systemImage: "trash")
                                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.warning)
                            }
                        }
                        Button { reveal?(path) } label: { Label("Show in Finder", systemImage: "arrow.up.forward.square") }
                            .buttonStyle(.borderless).foregroundStyle(reveal == nil ? EbbTheme.muted : EbbTheme.tide)
                            .disabled(reveal == nil)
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
        if enlarged && !closesCopiesFirst && fileDetails == nil && !scanDetails.isShown { resizeButton.keyboardShortcut(.cancelAction) }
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
        if showing && fileDetails == nil && !scanDetails.isShown { button.keyboardShortcut(.cancelAction) }
        else { button }
    }

    private var resizeButton: some View {
        Button { choices.comparisonExpanded.toggle() } label: { Image(systemName: enlarged ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }
            .buttonStyle(.borderless).accessibilityLabel(enlarged ? "Restore comparison layout" : "Enlarge comparison")
            .help(enlarged ? "Restore comparison layout · Esc" : "Enlarge comparison")
    }
}
