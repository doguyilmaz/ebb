import AppKit
import EbbCore
import SwiftUI

struct DuplicateFileDetailsSheet: View {
    struct Selection: Identifiable {
        let group: DuplicateGroup
        let left: DuplicateCopy
        let right: DuplicateCopy
        let revision: Int
        let filter: DuplicateResultFilter
        let filterHit: DuplicateFilterHit?
        var id: String { group.id }

        @MainActor func currentPair(in choices: DuplicateChoices) -> DuplicateComparisonPair? {
            guard choices.resultRevision == revision, choices.resultFilter == filter,
                  !choices.previewChangedMatches.contains(id), choices.selectedGroupID == nil || choices.selectedGroupID == id,
                  let pair = choices.comparisonPair(in: group, filterHit: filterHit) else { return nil }
            let sameOrder = pair.kept.path.utf8.elementsEqual(left.path.utf8) && pair.compared.path.utf8.elementsEqual(right.path.utf8)
            let swapped = pair.kept.path.utf8.elementsEqual(right.path.utf8) && pair.compared.path.utf8.elementsEqual(left.path.utf8)
            return sameOrder || swapped ? pair : nil
        }

        @MainActor func keep(_ copy: DuplicateCopy, in choices: DuplicateChoices) {
            guard let pair = currentPair(in: choices), pair.compared.path.utf8.elementsEqual(copy.path.utf8) else { return }
            choices.keep(copy.path, in: group, filterHit: filterHit)
        }

        @MainActor func include(_ copy: DuplicateCopy, _ included: Bool, in choices: DuplicateChoices) {
            guard let pair = currentPair(in: choices), pair.compared.path.utf8.elementsEqual(copy.path.utf8) else { return }
            choices.includeCopy(included, path: copy.path, in: group, revision: revision)
        }
    }

    let selection: Selection
    @ObservedObject var choices: DuplicateChoices
    let canEditDraft: Bool
    let supportsCopyReview: Bool
    let close: () -> Void
    @StateObject private var input = WindowKeyboardInput.State()

    var body: some View {
        let current = selection.currentPair(in: choices)
        let keeper = current?.kept ?? selection.left
        let leftInPlace = choices.leftCopies[selection.id] ?? []
        let skipped = choices.skippedGroups.contains(selection.id)
        let draft = DuplicateCopyListFilter(scope: .inReview, keeper: keeper.path, leftInPlace: leftInPlace, matchSkipped: skipped)
        let reviewCount = draft.reviewCount(total: selection.group.copies.count)
        let retainedCount = selection.group.copies.count - reviewCount
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Compare file details").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(DiskFormat.bytes(selection.group.size)) each")
                    .font(EbbTheme.body.weight(.medium)).monospacedDigit()
                    .accessibilityLabel("File size, \(DiskFormat.bytes(selection.group.size)) each")
            }.padding(.horizontal, 24).padding(.vertical, 17)
            WorkspaceDivider()
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        pair {
                            identity(selection.left, alongside: selection.right, draft: draft, isCurrent: current != nil)
                        } right: {
                            identity(selection.right, alongside: selection.left, draft: draft, isCurrent: current != nil)
                        }
                        pair {
                            actions(for: selection.left, draft: draft, isCurrent: current != nil, side: "left")
                        } right: {
                            actions(for: selection.right, draft: draft, isCurrent: current != nil, side: "right")
                        }
                    }
                    WorkspaceDivider()
                    Text("Modified · local time").font(EbbTheme.caption.weight(.semibold)).foregroundStyle(EbbTheme.secondary)
                    pair {
                        modified(selection.left)
                    } right: {
                        modified(selection.right)
                    }
                    WorkspaceDivider()
                    pair {
                        PathDetailLocation(path: selection.left.path, showsFullPath: true, showsKeyboardFocus: input.usesKeyboard)
                            .accessibilityElement(children: .contain).accessibilityLabel("Left copy location")
                    } right: {
                        PathDetailLocation(path: selection.right.path, showsFullPath: true, showsKeyboardFocus: input.usesKeyboard)
                            .accessibilityElement(children: .contain).accessibilityLabel("Right copy location")
                    }
                }.padding(.horizontal, 24).padding(.vertical, 17)
            }.frame(height: 320)
            WorkspaceDivider()
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    if current != nil {
                        Text("This match · \(reviewCount.formatted()) for review · \(retainedCount.formatted()) \(retainedCount == 1 ? "stays" : "stay")")
                            .font(EbbTheme.body.weight(.medium)).monospacedDigit()
                    }
                    Text(current == nil ? "The comparison changed. Close these details to return to the current results."
                         : "Details from the search. Choices only update your review draft.")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }.frame(minHeight: 38, alignment: .leading)
                Spacer()
                Button("Done", action: close).keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 24).padding(.vertical, 12)
        }
        .frame(width: 760).background(EbbTheme.panel)
        .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
        .onAppear {
            input.forwardingWindow = NSApp.keyWindow?.sheetParent ?? NSApp.keyWindow
        }
        .onExitCommand(perform: close)
    }

    private func pair<Left: View, Right: View>(@ViewBuilder left: () -> Left, @ViewBuilder right: () -> Right) -> some View {
        HStack(alignment: .top, spacing: 24) {
            left().frame(maxWidth: .infinity, alignment: .leading)
            right().frame(maxWidth: .infinity, alignment: .leading)
        }.overlay { WorkspaceDivider(axis: .vertical) }
    }

    private func identity(_ copy: DuplicateCopy, alongside other: DuplicateCopy,
                          draft: DuplicateCopyListFilter, isCurrent: Bool) -> some View {
        let name = URL(fileURLWithPath: copy.path).lastPathComponent
        let parent = (copy.path as NSString).deletingLastPathComponent
        let location = DiskFormat.comparisonFolder(for: copy.path, comparedWith: other.path)?.branch ?? (parent as NSString).lastPathComponent
        let kept = isCurrent && copy.path.utf8.elementsEqual(draft.keeper.utf8)
        let included = draft.contains(copy.path)
        let role = !isCurrent ? "Recorded copy" : kept ? "Kept copy" : draft.matchSkipped ? "Match skipped" : included ? "Selected for review" : "Stays in place"
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Image(systemName: kept ? "checkmark.circle.fill" : "doc.on.doc")
                    .frame(width: 16, height: 16).accessibilityHidden(true)
                Text(role)
            }.font(EbbTheme.caption.weight(.semibold)).foregroundStyle(kept ? EbbTheme.tide : EbbTheme.secondary)
            Text(name).font(EbbTheme.heading).lineLimit(2).truncationMode(.middle)
                .help(name).accessibilityAddTraits(.isHeader)
            Text(location).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .lineLimit(1).truncationMode(.middle).help(parent)
        }
    }

    private func actions(for copy: DuplicateCopy, draft: DuplicateCopyListFilter, isCurrent: Bool, side: String) -> some View {
        HStack(spacing: 12) {
            if isCurrent && !copy.path.utf8.elementsEqual(draft.keeper.utf8) {
                Button("Keep this copy") {
                    if canEditDraft { selection.keep(copy, in: choices) }
                }
                .buttonStyle(EbbButtonStyle(tone: .secondary))
                .disabled(!canEditDraft)
                .accessibilityLabel("Keep this copy, \(copy.path)")
                .accessibilityIdentifier("duplicates.details.keep-\(side)")
                if supportsCopyReview && !draft.matchSkipped {
                    Toggle("Review this copy", isOn: Binding(get: { draft.contains(copy.path) }, set: { checked in
                        if canEditDraft { selection.include(copy, checked, in: choices) }
                    }))
                    .toggleStyle(.checkbox).font(EbbTheme.caption)
                    .disabled(!canEditDraft)
                    .accessibilityLabel("Review this copy, \(copy.path)")
                    .accessibilityIdentifier("duplicates.details.review-\(side)")
                }
            }
        }.frame(height: 26, alignment: .leading)
    }

    private func modified(_ copy: DuplicateCopy) -> some View {
        let time = copy.mtime > 0
            ? Date(timeIntervalSince1970: Double(copy.mtime)).formatted(.dateTime.year().month(.abbreviated).day().hour().minute().second())
            : "Unknown"
        return Text(time).font(EbbTheme.body).monospacedDigit().textSelection(.enabled)
            .accessibilityLabel("Modified: \(time)")
    }
}
