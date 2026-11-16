import EbbCore
import SwiftUI

struct DuplicatesView: View {
    @ObservedObject var store: EbbStore
    @AppStorage("duplicates.minimum") private var minimum = 10
    @AppStorage("duplicates.comparison") private var comparison = true
    @ObservedObject private var choices: DuplicateChoices

    init(store: EbbStore) { self.store = store; choices = store.duplicateChoices }
    private var groups: [DuplicateGroup] { store.duplicates?.result?.groups ?? [] }
    private var hasExtras: Bool {
        groups.contains { group in
            let keeper = group.copyToKeep(preferred: choices.kept[group.id])?.path
            return group.copies.contains { $0.path != keeper }
        }
    }
    private var extraBytes: UInt64 { groups.reduce(0) { $0 + $1.extraBytes(keeping: choices.kept[$1.id]) } }
    private var optionsChanged: Bool {
        guard let result = store.duplicates?.result else { return false }
        let size = UInt64([1, 10, 100].contains(minimum) ? minimum : 10) * 1_000_000
        let path = choices.scope(for: store.status?.last?.root) ?? store.status?.last?.root
        return result.minSize != max(size, 1 << 20) || path != result.root
    }

    var body: some View {
        let result = store.duplicates?.result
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
                if let result {
                    Text("Last search · " + DiskFormat.locationName(result.root) + " · " + DiskFormat.date(result.time))
                        .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle)
                        .help(result.root + " · " + (result.minSize.map { "Files at least " + DiskFormat.bytes($0) } ?? "Minimum size not recorded"))
                    if optionsChanged { Text("New options apply on search").font(.system(size: 12)).foregroundStyle(EbbTheme.orange).fixedSize() }
                }
                Spacer(minLength: 0)
            }.frame(height: 30).padding(.horizontal, 24).padding(.bottom, 12)
            if let message = store.duplicates?.error, !message.isEmpty {
                Text(message).font(.system(size: 13)).foregroundStyle(EbbTheme.orange).lineLimit(2).padding(.horizontal, 24).padding(.bottom, 10)
            }
            if groups.isEmpty {
                EmptyState(title: store.duplicateRunning ? "Searching for duplicates…" : result == nil ? "Find identical files" : "No duplicates found",
                    message: store.duplicateRunning ? "Comparing file content in the chosen location." : result == nil ? "Search the whole scan or choose a folder. Images, PDFs and other files are matched by their exact content." : "No identical files were found in the last search.", symbol: "doc.on.doc") { EmptyView() }
            } else if comparison, let result {
                DuplicateComparisonWorkspace(result: result, choices: choices, reveal: store.reveal)
                    .padding(.horizontal, 24).padding(.bottom, 14)
            } else {
                DuplicateFilesOutline(groups: groups, choices: choices, reveal: store.reveal)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal, 24).padding(.bottom, 14)
            }
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(groups.count.formatted()) matches · \(DiskFormat.bytes(extraBytes)) in extra copies").font(.system(size: 13, weight: .semibold))
                    Text(review.message).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if review.offersReconnect { Button("Reconnect") { Task { await store.reconnect() } }.disabled(store.working) }
                Button("Review extra copies") {
                    if let result {
                        let selection = result.removalSelection(keeping: choices.kept)
                        Task { await store.plan(.init(source: "ui", duplicates: selection)) }
                    }
                }.buttonStyle(EbbButtonStyle(tone: .primary)).disabled(!hasExtras || store.working || !review.canReview)
            }.padding(.horizontal, 24).padding(.vertical, 12).background(EbbTheme.panel)
                .overlay(alignment: .top) { Rectangle().fill(EbbTheme.line).frame(height: 0.5) }
        }.onChange(of: store.duplicates?.result) { _ in
            choices.kept.removeAll(); choices.compared.removeAll(); choices.comparisonScrollPositions.removeAll()
            choices.previews.clear()
        }
    }
}
