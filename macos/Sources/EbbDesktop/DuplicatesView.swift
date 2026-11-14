import EbbCore
import SwiftUI

struct DuplicatesView: View {
    @ObservedObject var store: EbbStore
    @AppStorage("duplicates.minimum") private var minimum = 10
    @ObservedObject private var choices: DuplicateChoices

    init(store: EbbStore) {
        self.store = store
        choices = store.duplicateChoices
    }

    private var groups: [DuplicateGroup] { store.duplicates?.result?.groups ?? [] }
    private var extras: [String] { groups.flatMap { $0.extraPaths(keeping: choices.kept[$0.id]) } }
    private var extraBytes: UInt64 { groups.reduce(0) { $0 + $1.extraBytes(keeping: choices.kept[$1.id]) } }
    private var selectedMinimum: Int { [1, 10, 100].contains(minimum) ? minimum : 10 }
    private var minimumBytes: UInt64 { UInt64(selectedMinimum) * 1_000_000 }
    private var sizeChanged: Bool {
        guard let result = store.duplicates?.result else { return false }
        return result.minSize != max(minimumBytes, 1 << 20)
    }

    var body: some View {
        let presentedResult = store.duplicates?.result
        let review = DuplicateReviewReadiness(checking: store.loading || store.duplicateRunning,
            supported: store.supportsVerifiedDuplicateRemoval, result: presentedResult, staleResultTime: store.staleDuplicateResultTime)
        VStack(spacing: 0) {
            EbbPageHeading(title: "Duplicates", subtitle: "Find identical files. Keep one copy and review the rest.").padding(22)
            HStack(spacing: 8) {
                EbbLabel(text: "Minimum file size").padding(.trailing, 7)
                ForEach([1, 10, 100], id: \.self) { size in
                    Button("\(size) MB") { minimum = size }
                        .buttonStyle(EbbButtonStyle(tone: selectedMinimum == size ? .primary : .secondary))
                        .disabled(store.duplicateRunning)
                }
                Spacer()
                if store.duplicateRunning {
                    OperationProgressView(state: store.liveOperations)
                    Button("Stop search") { Task { await store.stopDuplicates() } }
                } else {
                    Button(presentedResult == nil ? "Find duplicates" : "Search again") { Task { await store.findDuplicates(minSize: minimumBytes) } }
                        .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.working || store.status?.last == nil)
                }
            }.padding(.horizontal, 22).padding(.bottom, 20)
            if let result = store.duplicates?.result {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text("Last search · " + DiskFormat.locationName(result.root) + " · " + DiskFormat.date(result.time)).font(.system(size: 13, weight: .medium))
                        .lineLimit(1).truncationMode(.middle)
                        .help(result.root)
                    if let size = result.minSize {
                        Text("Files at least " + DiskFormat.bytes(size)).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).fixedSize()
                    }
                    Spacer(minLength: 0)
                    if sizeChanged {
                        Text("Size applies to the next search").font(.system(size: 13)).foregroundStyle(EbbTheme.muted).fixedSize()
                    }
                }.lineLimit(1).frame(height: 20).padding(.horizontal, 22).padding(.bottom, 6)
                HStack(spacing: 12) {
                    Text(review.message)
                        .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1)
                    Spacer(minLength: 0)
                    if review.offersReconnect {
                        Button("Reconnect") { Task { await store.reconnect() } }
                            .font(.system(size: 13)).disabled(store.cleaning || store.busyAction != nil)
                            .help("Reconnect after updating the running app or its background service")
                    }
                }.frame(height: 24).padding(.horizontal, 22).padding(.bottom, 12)
            }
            if let message = store.duplicates?.error, !message.isEmpty {
                Text(message).foregroundStyle(EbbTheme.orange).padding(15)
            }
            if groups.isEmpty {
                EmptyState(title: store.duplicateRunning ? "Searching for duplicates…" : store.duplicates?.result == nil ? "Find identical files" : "No duplicates found",
                    message: store.duplicateRunning ? "Comparing file content from your last scan." : store.duplicates?.result == nil ? "Choose a minimum size and search your last scan. Matches are based on file content." : "No identical files were found in the last search.", symbol: "doc.on.doc") { EmptyView() }
            } else {
                DuplicateFilesOutline(groups: groups, choices: choices, reveal: store.reveal)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 13))
                    .padding(.horizontal, 22).padding(.bottom, 20)
            }
            EbbSelectionFooter(summary: "\(groups.count.formatted()) \(groups.count == 1 ? "group" : "groups") · \(DiskFormat.bytes(extraBytes)) in extra copies",
                actionTitle: "Review extra copies", disabled: extras.isEmpty || store.working || !review.canReview) {
                if let presentedResult {
                    let selection = presentedResult.removalSelection(keeping: choices.kept)
                    Task { await store.plan(.init(source: "ui", duplicates: selection)) }
                }
            }
        }.onChange(of: store.duplicates?.result) { _ in choices.kept.removeAll() }
    }
}
