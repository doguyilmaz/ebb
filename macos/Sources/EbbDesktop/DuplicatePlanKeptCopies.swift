import SwiftUI

struct DuplicatePlanKeptCopies: View {
    let paths: [String]
    var keepers: FilePathSet? = nil
    var spellings: [FilePathKey: String] = [:]
    let showsSearch: Bool
    let visible: Bool
    let disabled: Bool
    var recorded = false
    @State private var query = ""
    @State private var result: SearchResult?

    private struct SearchRequest: Equatable, Sendable {
        let query: String
        let paths: [String]

        func matchesPaths(_ other: [String]) -> Bool {
            guard paths.count == other.count else { return false }
            let shared = paths.withUnsafeBufferPointer { lhs in
                other.withUnsafeBufferPointer { rhs in lhs.baseAddress == rhs.baseAddress }
            }
            return shared || zip(paths, other).allSatisfy { $0.utf8.elementsEqual($1.utf8) }
        }

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.query == rhs.query && lhs.matchesPaths(rhs.paths)
        }
    }

    private struct SearchResult {
        let request: SearchRequest
        let matches: [String]
    }

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = term.isEmpty ? nil : SearchRequest(query: term, paths: paths)
        let displayed = result.flatMap { request != nil && $0.request.matchesPaths(paths) ? $0 : nil }
        let matchingPaths = displayed?.matches ?? paths
        let displayedQuery = displayed?.request.query ?? ""
        let searching = request != displayed?.request
        return VStack(spacing: 0) {
            if visible {
                if showsSearch {
                    HStack(spacing: 16) {
                        EbbSearchField(prompt: "Find a kept location", text: $query)
                            .frame(width: 248).disabled(disabled)
                        Spacer(minLength: 0)
                        Text(searching ? "Searching… · Showing previous locations" :
                            "\(matchingPaths.count.formatted()) of \(paths.count.formatted()) kept locations")
                            .font(EbbTheme.caption).monospacedDigit().foregroundStyle(EbbTheme.secondary).lineLimit(1)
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
                    if matchingPaths.isEmpty {
                        Text("No matching kept locations").foregroundStyle(EbbTheme.secondary)
                            .padding(.vertical, 16)
                    }
                    ForEach(matchingPaths, id: \.reviewPathKey) { path in
                        VStack(alignment: .leading, spacing: 6) {
                            PathDetailLocation(path: path, showsFullPath: true, title: (path as NSString).lastPathComponent,
                                               annotation: keepers.map { $0.contains(path) ? "Selected keeper" : "Left unchecked" })
                            if let label = spellings[path.reviewPathKey] {
                                PlanPathSpelling(path: path, label: label)
                            }
                        }
                        .padding(.vertical, 12)
                        .overlay(alignment: .bottom) { WorkspaceDivider() }
                    }
                }
                .padding(.horizontal, 24)
                .id(displayedQuery)
                .background(RetainedScrollVisibility(visible: visible, topOnChangeOf: displayedQuery).frame(width: 0, height: 0))
            }
            .frame(maxHeight: .infinity)
        }
        .task(id: request) {
            guard !Task.isCancelled else { return }
            guard let request else { result = nil; return }
            guard result?.request != request else { return }
            await search(request)
        }
    }

    private func search(_ request: SearchRequest) async {
        let worker = Task.detached(priority: .userInitiated) { () -> [String] in
            var matches: [String] = []
            for (index, path) in request.paths.enumerated() {
                if index.isMultiple(of: 128), Task.isCancelled { return [] }
                if path.localizedStandardContains(request.query) { matches.append(path) }
            }
            return matches
        }
        let matches = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
        if !Task.isCancelled, query.trimmingCharacters(in: .whitespacesAndNewlines) == request.query {
            result = SearchResult(request: request, matches: matches)
        }
    }
}

private extension String {
    var reviewPathKey: FilePathKey { FilePathKey(path: self) }
}
