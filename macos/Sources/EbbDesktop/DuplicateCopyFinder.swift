import EbbCore
import SwiftUI

struct DuplicateCopyFinder: View {
    private let source: DuplicateCopySearchRows
    private let root: String?
    private let originalRow: Int
    let choose: (String) -> Void
    let close: () -> Void
    @State private var worker = DuplicateCopySearch()
    @State private var query = ""
    @State private var rows: DuplicateCopySearchRows
    @State private var selection: Int

    init(group: DuplicateGroup, keeper: Int, position: Int, root: String? = nil, choose: @escaping (String) -> Void, close: @escaping () -> Void) {
        let source = DuplicateCopySearchRows(group: group, keeper: keeper)
        self.source = source
        self.root = root
        self.originalRow = position - 1
        self.choose = choose
        self.close = close
        _rows = State(initialValue: source)
        _selection = State(initialValue: position - 1)
    }

    private var ready: Bool { FilePathKey.matches(rows.query, query) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(EbbTheme.tide).accessibilityHidden(true)
                PaletteSearchInput(text: $query, submit: { submit(selection) }, move: { delta in
                    guard ready, rows.count > 0 else { return }
                    selection = min(rows.count - 1, max(0, selection + delta))
                }, cancel: close, placeholder: "Find a copy by name or folder", accessibilityName: "Find a comparison copy")
                .frame(height: 30)
            }.padding(.horizontal, 14).padding(.vertical, 7)
            WorkspaceDivider()
            ZStack {
                DuplicateCopySearchList(rows: rows, root: root, selection: $selection, choose: { displayed, row in
                    guard displayed === rows else { return }
                    submit(row)
                }, cancel: close)
                    .disabled(!ready)
                if ready && rows.count == 0 {
                    Text("No copies match this search").font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                }
            }
            WorkspaceDivider()
            HStack {
                Text(ready ? "\(rows.count.formatted()) \(rows.count == 1 ? "copy" : "copies")" : "Searching…")
                Spacer()
                Text("Return to compare")
            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .padding(.horizontal, 14).padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onExitCommand(perform: close)
        .accessibilityAction(.escape, close)
        .background(EbbTheme.paper)
        .task(id: FilePathKey(path: query)) {
            let text = query
            guard !FilePathKey.matches(rows.query, text),
                  let result = try? await worker.rows(in: source, matching: text),
                  !Task.isCancelled, FilePathKey.matches(text, query) else { return }
            rows = result
            selection = text.isEmpty ? originalRow : 0
        }
    }

    private func submit(_ row: Int) {
        guard ready, let copy = rows.copy(at: row) else { return }
        choose(copy.path)
    }
}
