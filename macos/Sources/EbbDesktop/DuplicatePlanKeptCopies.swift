import SwiftUI

struct DuplicatePlanKeptCopies: View {
    let paths: [String]
    var keepers: Set<String>? = nil
    let showsSearch: Bool
    let visible: Bool
    let disabled: Bool
    var recorded = false
    @State private var query = ""
    @State private var result: SearchResult?

    private struct SearchResult {
        let query: String
        let paths: [String]
    }

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matchingPaths = term.isEmpty ? paths : result.flatMap { $0.query == term ? $0.paths : nil }
        return ScrollViewReader { scroll in
            VStack(spacing: 0) {
                if visible {
                    if showsSearch {
                        HStack(spacing: 16) {
                            EbbSearchField(prompt: "Find a kept location", text: $query)
                                .frame(width: 248).disabled(disabled)
                            Spacer(minLength: 0)
                            Text(filterStatus(matchingPaths))
                                .font(EbbTheme.caption).monospacedDigit().foregroundStyle(EbbTheme.secondary)
                        }
                        .padding(.horizontal, 24).frame(height: 38)
                    }
                    Text(recorded ? "Location recorded during review" : "Kept file and location")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 32)
                } else {
                    Color.clear.frame(height: showsSearch ? 70 : 32).accessibilityHidden(true)
                }
                WorkspaceDivider()
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 0).id("duplicateKeptPathsTop").accessibilityHidden(true)
                        if let matchingPaths, matchingPaths.isEmpty {
                            Text("No matching kept locations").foregroundStyle(EbbTheme.secondary)
                                .padding(.vertical, 16)
                        }
                        ForEach(matchingPaths ?? [], id: \.self) { path in
                            PathDetailLocation(path: path, showsFullPath: true, title: (path as NSString).lastPathComponent,
                                               annotation: keepers.map { $0.contains(path) ? "Selected keeper" : "Left unchecked" })
                                .padding(.vertical, 12)
                                .overlay(alignment: .bottom) { WorkspaceDivider() }
                        }
                    }
                    .padding(.horizontal, 24)
                    .background(RetainedScrollVisibility(visible: visible).frame(width: 0, height: 0))
                }
                .frame(maxHeight: .infinity)
                .onChange(of: term) { _ in scroll.scrollTo("duplicateKeptPathsTop", anchor: .top) }
            }
        }
        .task(id: term) {
            guard !term.isEmpty else {
                result = nil
                return
            }
            let worker = Task.detached(priority: .userInitiated) { [paths] () -> [String] in
                var matches: [String] = []
                for (index, path) in paths.enumerated() {
                    if index.isMultiple(of: 128), Task.isCancelled { return [] }
                    if path.localizedStandardContains(term) { matches.append(path) }
                }
                return matches
            }
            let matches = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
            if !Task.isCancelled { result = SearchResult(query: term, paths: matches) }
        }
    }

    private func filterStatus(_ matches: [String]?) -> String {
        guard let matches else { return "Searching…" }
        return "\(matches.count.formatted()) of \(paths.count.formatted()) kept locations"
    }
}
