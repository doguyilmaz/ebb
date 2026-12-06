import EbbCore
import SwiftUI

struct TrashResultDetails: View {
    let operation: EbbCore.Operation
    let outcome: TrashOutcome
    var closeTitle = "Back to results"
    let onClose: () -> Void
    @State private var query = ""
    @FocusState private var backFocused: Bool

    static func summary(_ outcome: TrashOutcome) -> String {
        [(outcome.removed, "deleted"), (outcome.kept, "kept"),
         (outcome.incomplete, "incomplete"), (outcome.unprocessed, "not processed")]
            .filter { $0.0 > 0 }
            .map { "\($0.0.formatted()) \($0.1)" }
            .joined(separator: " · ")
    }

    var body: some View {
        let total = outcome.removed + outcome.kept + outcome.incomplete + outcome.unprocessed
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Button(action: onClose) { Label(closeTitle, systemImage: "chevron.left") }
                    .focused($backFocused)
                Text("Trash results").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                Spacer()
            }.padding(.horizontal, 24).frame(height: 46)
            WorkspaceDivider()
            VStack(alignment: .leading, spacing: 6) {
                Text(Self.summary(outcome)).font(EbbTheme.body.weight(.medium))
                Text(operation.path).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(operation.path)
                if total > outcome.entries.count {
                    Text("History shows \(outcome.entries.count.formatted()) of \(total.formatted()) items.")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
                if let error = operation.error, !error.isEmpty {
                    Text(error).font(EbbTheme.caption).foregroundStyle(EbbTheme.warning)
                        .lineLimit(2).help(error)
                }
                if outcome.entries.count > 12 {
                    EbbSearchField(prompt: "Find a Trash result", text: $query).frame(width: 250)
                }
            }.padding(.horizontal, 24).padding(.vertical, 14)
            WorkspaceDivider()
            ScrollViewReader { scroll in
                WorkspaceScrollView { results.padding(.horizontal, 24).padding(.bottom, 14) }
                    .onChange(of: query) { _ in scroll.scrollTo("trash-results-top", anchor: .top) }
            }
        }
        .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
        .onAppear { backFocused = true }
        .onExitCommand(perform: onClose)
    }

    private var results: some View {
        let filter = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = outcome.entries.indices.filter {
            filter.isEmpty || outcome.entries[$0].name.localizedStandardContains(filter)
        }
        return LazyVStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 1).id("trash-results-top").accessibilityHidden(true)
            if matches.isEmpty {
                Text(filter.isEmpty ? "No item details saved" : "No matching results")
                    .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary).padding(.vertical, 14)
            }
            section("Permanently deleted", indices: matches.filter { outcome.entries[$0].state == "removed" })
            section("Kept", indices: matches.filter { outcome.entries[$0].state == "kept" })
            section("Incomplete", indices: matches.filter { outcome.entries[$0].state == "incomplete" })
            section("Not processed", indices: matches.filter { outcome.entries[$0].state == "unprocessed" })
        }
    }

    @ViewBuilder private func section(_ title: String, indices: [Int]) -> some View {
        if !indices.isEmpty {
            Section {
                ForEach(indices, id: \.self) { index in row(outcome.entries[index]) }
            } header: {
                Text(title).font(EbbTheme.caption.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                    .background(EbbTheme.raised)
            }
        }
    }

    private func row(_ entry: TrashOutcomeEntry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: entry.folder ? "folder" : "doc")
                .foregroundStyle(EbbTheme.secondary).frame(width: 16).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.name).font(EbbTheme.body).lineLimit(2).truncationMode(.middle)
                    .textSelection(.enabled).help(entry.name)
                if let removed = entry.removedWithin, removed > 0 {
                    Text(removed == 1 ? "1 entry removed inside this folder" : "\(removed.formatted()) entries removed inside this folder")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
                if let reason = entry.reason {
                    Text(reason).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .overlay(alignment: .bottom) { WorkspaceDivider() }
    }
}
