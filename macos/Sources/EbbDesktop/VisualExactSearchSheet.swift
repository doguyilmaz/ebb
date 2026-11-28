import EbbRuntime
import SwiftUI

struct VisualExactSearchSheet: View {
    let selection: VisualExactSearch
    let search: (DuplicatePreviewRequest) async throws -> Void
    let close: () -> Void
    @State private var selected: DuplicatePreviewRequest
    @State private var task: Task<Void, Never>?
    @State private var failure: String?
    @FocusState private var focusedSource: String?

    init(selection: VisualExactSearch, search: @escaping (DuplicatePreviewRequest) async throws -> Void, close: @escaping () -> Void) {
        self.selection = selection; self.search = search; self.close = close
        _selected = State(initialValue: selection.candidate ?? selection.reference)
    }

    @ViewBuilder var body: some View {
        if #available(macOS 13.0, *) { contents.defaultFocus($focusedSource, selected.path) }
        else { contents }
    }

    private var contents: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Find exact copies").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Label {
                    Text(DiskFormat.locationName(selection.folder)).lineLimit(1).truncationMode(.middle)
                } icon: { Image(systemName: "folder") }
                .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary).help(selection.folder)
                .accessibilityLabel("Search in \(selection.folder)")
            }
            VStack(spacing: 5) {
                row(selection.reference, role: "Reference file")
                if let candidate = selection.candidate { row(candidate, role: "Comparison file") }
            }.disabled(task != nil)
            HStack(spacing: 8) {
                if task != nil { ProgressView().controlSize(.small).frame(width: 16) }
                Text(status).font(EbbTheme.caption).foregroundStyle(failure == nil ? EbbTheme.secondary : EbbTheme.orange)
                    .lineLimit(2)
            }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 34)
            HStack(spacing: 10) {
                Spacer()
                Button("Cancel") { close() }.keyboardShortcut(.cancelAction)
                Button("Search for copies", action: submit).buttonStyle(EbbButtonStyle(tone: .primary))
                    .keyboardShortcut(.defaultAction).disabled(task != nil)
            }
        }.padding(22).frame(width: 444).background(EbbTheme.paper).buttonStyle(EbbButtonStyle())
            .onDisappear { task?.cancel() }
    }

    private var status: String {
        if task != nil { return "Checking the selected file…" }
        if let failure { return failure }
        if selection.replacesResult { return "Starting replaces the current Exact copies result and its draft." }
        return "Checks file content in this folder. A removal review is a separate step."
    }

    private func row(_ source: DuplicatePreviewRequest, role: String) -> some View {
        let name = URL(fileURLWithPath: source.path).lastPathComponent
        return Button {
            selected = source; failure = nil
        } label: {
            HStack(spacing: 9) {
                Image(systemName: source == selected ? "checkmark.circle.fill" : "circle").foregroundStyle(EbbTheme.tide)
                VStack(alignment: .leading, spacing: 3) {
                    Text(role).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    Text(name).font(EbbTheme.body.weight(.medium)).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 6)
                Text(DiskFormat.bytes(source.logicalBytes)).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .monospacedDigit().fixedSize()
            }.padding(.horizontal, 10).frame(height: 46).contentShape(Rectangle())
        }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 7, selected: source == selected, showsBorder: true, focused: focusedSource == source.path))
            .focused($focusedSource, equals: source.path).modifier(QuietFocusStyle()).help(source.path)
            .accessibilityLabel("\(role), \(name), \(DiskFormat.bytes(source.logicalBytes))")
            .accessibilityAddTraits(source == selected ? .isSelected : [])
    }

    private func submit() {
        guard task == nil else { return }
        let source = selected
        failure = nil
        task = Task {
            defer { task = nil }
            do {
                try await search(source)
                if !Task.isCancelled { close() }
            } catch {
                guard !Task.isCancelled else { return }
                if let error = error as? DuplicatePreviewError, error == .changed || error == .unverified {
                    failure = "Compare this file again to check its current version."
                } else {
                    failure = "The file couldn’t be verified. Check the location and try again."
                }
            }
        }
    }
}
