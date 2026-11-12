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

    var body: some View {
        VStack(spacing: 0) {
            EbbPageHeading(title: "Duplicates", subtitle: "Find identical files. Keep one copy and review the rest.").padding(22)
            HStack(spacing: 8) {
                EbbLabel(text: "Files above").padding(.trailing, 7)
                ForEach([1, 10, 100], id: \.self) { size in
                    Button("\(size) MB") { minimum = size }
                        .buttonStyle(EbbButtonStyle(tone: minimum == size ? .primary : .secondary))
                        .disabled(store.duplicateRunning)
                }
                Spacer()
                if store.duplicateRunning {
                    OperationProgressView(state: store.liveOperations)
                    Button("Stop search") { Task { await store.stopDuplicates() } }
                } else {
                    Button("Find duplicates") { Task { await store.findDuplicates(minSize: UInt64(minimum) * 1_000_000) } }
                        .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.working || store.status?.last == nil)
                }
            }.padding(.horizontal, 22).padding(.bottom, 20)
            if let message = store.duplicates?.error, !message.isEmpty {
                Text(message).foregroundStyle(EbbTheme.orange).padding(15)
            }
            if groups.isEmpty {
                EmptyState(title: store.duplicateRunning ? "Searching for duplicates…" : store.duplicates?.result == nil ? "Find identical files" : "No duplicates found",
                    message: store.duplicateRunning ? "Comparing file content from your last scan." : store.duplicates?.result == nil ? "Choose a minimum size and search your last scan. Matches are based on file content." : "No identical files were found above this size.", symbol: "doc.on.doc") { EmptyView() }
            } else {
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                            VStack(alignment: .leading, spacing: 15) {
                                HStack {
                                    EbbLabel(text: "Group \(index + 1)")
                                    Text("\(group.copies.count) identical copies").font(EbbTheme.strong(14))
                                    Spacer()
                                    Text("\(DiskFormat.bytes(group.size)) each").font(EbbTheme.mono(11))
                                }
                                ForEach(Array(group.copies.enumerated()), id: \.element.path) { position, copy in
                                    let keep = (choices.kept[group.id] ?? group.copies.first?.path) == copy.path
                                    HStack(spacing: 14) {
                                        Button { choices.kept[group.id] = copy.path } label: {
                                            Label(keep ? "Keep" : "Keep this", systemImage: keep ? "largecircle.fill.circle" : "circle")
                                                .font(EbbTheme.body(11)).foregroundStyle(keep ? EbbTheme.green : EbbTheme.muted)
                                        }.buttonStyle(.plain).frame(width: 90, alignment: .leading)
                                            .accessibilityLabel("Keep \(copy.path)").accessibilityValue(keep ? "Selected" : "Not selected")
                                        Text(copy.path).font(EbbTheme.mono(10)).lineLimit(2).textSelection(.enabled)
                                        Spacer()
                                        Button { store.reveal(copy.path) } label: { Image(systemName: "arrow.up.forward.square") }
                                            .buttonStyle(EbbButtonStyle(tone: .quiet)).accessibilityLabel("Show copy in Finder")
                                    }
                                }
                            }.padding(20).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 13))
                                .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(EbbTheme.line.opacity(0.5), lineWidth: 0.5))
                        }
                    }.padding(.horizontal, 22).padding(.bottom, 25)
                }
            }
            EbbSelectionFooter(summary: "\(groups.count) \(groups.count == 1 ? "group" : "groups") · \(DiskFormat.bytes(store.duplicates?.result?.wasted ?? 0)) in extra copies",
                actionTitle: "Review extra copies", disabled: extras.isEmpty || store.working) {
                Task { await store.plan(.init(paths: extras, source: "ui")) }
            }
        }.onChange(of: store.duplicates?.result) { _ in choices.kept.removeAll() }
    }
}
