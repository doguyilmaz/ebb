import EbbCore
import SwiftUI

struct DuplicatesView: View {
    @ObservedObject var store: EbbStore
    @AppStorage("duplicates.minimum") private var minimum = 10
    @AppStorage("duplicates.comparison") private var comparison = true
    @ObservedObject private var choices: DuplicateChoices
    @StateObject private var projection = DuplicateResultProjectionCache()

    init(store: EbbStore) { self.store = store; choices = store.duplicateChoices }
    private var groups: [DuplicateGroup] { store.duplicates?.result?.groups ?? [] }
    private var visibleGroups: [DuplicateGroup] {
        guard let result = store.duplicates?.result else { projection.clear(); return [] }
        if result.referencePath != nil { return result.groups }
        return projection.groups(in: result, filter: choices.resultFilter, keeping: choices.kept)
    }
    private var resultFiltered: Bool { store.duplicates?.result?.referencePath == nil && choices.resultFilter.isActive }
    private func hasExtras(in groups: [DuplicateGroup]) -> Bool {
        groups.contains { group in
            let keeper = group.copyToKeep(preferred: choices.kept[group.id])?.path
            return group.copies.contains { $0.path != keeper }
        }
    }
    private var optionsChanged: Bool {
        guard let result = store.duplicates?.result else { return false }
        let size = UInt64([1, 10, 100].contains(minimum) ? minimum : 10) * 1_000_000
        let path = choices.scope(for: store.status?.last?.root) ?? store.status?.last?.root
        let reference = choices.reference(for: store.status?.last?.root)
        return path != result.root || reference != result.referencePath || reference == nil && result.minSize != max(size, 1 << 20)
    }

    var body: some View {
        let result = store.duplicates?.result
        let outcome = DuplicateSearchOutcome(result: result, running: store.duplicateRunning, error: store.duplicates?.error, stopped: store.duplicates?.stopped ?? false)
        let visible = visibleGroups
        let extraBytes = visible.reduce(0) { $0 + $1.extraBytes(keeping: choices.kept[$1.id]) }
        let review = DuplicateReviewReadiness(checking: store.loading || store.duplicateRunning,
            supported: store.supportsVerifiedDuplicateRemoval, result: result, staleResultTime: store.staleDuplicateResultTime)
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text("Duplicates").font(.system(size: 24, weight: .semibold))
                Text("Identical content. Compare the copies, then choose what stays.")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                Spacer(minLength: 0)
            }.padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 16)
            DuplicateSearchControls(store: store, choices: choices, minimum: $minimum)
            HStack(spacing: 14) {
                Picker("Results view", selection: $comparison) {
                    Text("Compare").tag(true)
                    Text("Groups").tag(false)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 176)
                if store.busyAction == "Starting duplicate search…" {
                    ProgressView().controlSize(.small)
                    Text("Starting search…").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                } else if store.duplicateRunning {
                    DuplicateSearchProgress(state: store.liveOperations).frame(width: 240, alignment: .leading)
                } else if let result {
                    let record = DuplicateSearchRecord(result)
                    Text(record.title)
                        .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle)
                        .help(record.detail)
                    if result.skipped > 0 {
                        Text("\(result.skipped.formatted()) unchecked").font(.system(size: 12)).foregroundStyle(EbbTheme.orange).fixedSize()
                            .help("These files could not be read or changed during the search. Shown matches were still verified by content.")
                    }
                    if optionsChanged { Text("New options apply on search").font(.system(size: 12)).foregroundStyle(EbbTheme.orange).fixedSize() }
                }
                Spacer(minLength: 0)
            }.frame(height: 30).padding(.horizontal, 24).padding(.bottom, 12)
            if let message = store.duplicates?.error, !message.isEmpty {
                Text(message).font(.system(size: 13)).foregroundStyle(EbbTheme.orange).lineLimit(2).help(message).padding(.horizontal, 24).padding(.bottom, 10)
            }
            if groups.isEmpty {
                EmptyState(title: outcome.title, message: outcome.message, symbol: "doc.on.doc") { EmptyView() }
            } else if comparison, let result {
                DuplicateComparisonWorkspace(result: result, matches: visible, choices: choices, reveal: store.reveal,
                    canReview: !store.working && review.canReview) { group in
                        let selection = result.removalSelection(keeping: choices.kept, including: [group.id])
                        Task { await store.plan(.init(source: "ui", duplicates: selection)) }
                    }
                    .padding(.horizontal, 24).padding(.bottom, 14)
            } else {
                VStack(spacing: 0) {
                    if result?.referencePath == nil {
                        DuplicateResultControls(choices: choices, horizontal: true).padding(18)
                        Divider()
                    }
                    if visible.isEmpty {
                        Text("No matches in this view. Try another type, name or location.")
                            .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        DuplicateFilesOutline(groups: visible, choices: choices, reveal: store.reveal)
                    }
                }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal, 24).padding(.bottom, 14)
            }
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text((resultFiltered ? "\(visible.count.formatted()) of \(groups.count.formatted()) matches" : "\(groups.count.formatted()) \(groups.count == 1 ? "match" : "matches")") + " · \(DiskFormat.bytes(extraBytes)) in extra copies").font(.system(size: 13, weight: .semibold))
                    Text(review.message).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if review.offersReconnect { Button("Reconnect") { Task { await store.reconnect() } }.disabled(store.working) }
                Button(resultFiltered ? "Review filtered matches" : "Review extra copies") {
                    if let result {
                        let selection = result.removalSelection(keeping: choices.kept, including: Set(visible.map(\.id)))
                        Task { await store.plan(.init(source: "ui", duplicates: selection)) }
                    }
                }.buttonStyle(EbbButtonStyle(tone: .primary)).disabled(!hasExtras(in: visible) || store.working || !review.canReview)
                    .help(resultFiltered ? "Review extra copies only in the filtered matches. Hidden matches stay untouched." : "Review extra copies in all matches")
            }.padding(.horizontal, 24).padding(.vertical, 12).background(EbbTheme.panel)
                .overlay(alignment: .top) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
        // A completed search owns a fresh native layout tree. AppKit document
        // sizing from the previous result must not leak into a different search
        // mode. Search options and keep/preview ownership live in choices.
        }.id(result?.time).onChange(of: store.duplicates?.result) { _ in
            choices.kept.removeAll(); choices.compared.removeAll(); choices.comparisonScrollPositions.removeAll()
            choices.previews.clear()
        }
    }
}
