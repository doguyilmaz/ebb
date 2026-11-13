import EbbCore
import SwiftUI

struct FindingDetailView: View {
    @ObservedObject var store: EbbStore
    let finding: FindingView
    @State private var ignoring = false
    @State private var ignored: Bool
    @State private var showsNote = false

    init(store: EbbStore, finding: FindingView) {
        self.store = store
        self.finding = finding
        _ignored = State(initialValue: finding.ignored)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(finding.why).textSelection(.enabled)
            Text("If you remove it").font(EbbTheme.strong(12))
            Text(finding.impact).foregroundStyle(EbbTheme.secondary)
            if let action = finding.actions.first {
                Text(action.kind == "manual" ? "Handle in the owning app" : action.kind == "trash" ? "Move to Trash" : action.kind == "delete" || action.kind == "empty-trash" ? "Delete permanently" : "Run the app’s cleanup tool").font(EbbTheme.strong(12))
                if let hint = action.hint, !hint.isEmpty { Text(hint).font(EbbTheme.mono(11)).textSelection(.enabled) }
            }
            if finding.alloc > finding.bytes {
                Text("\(DiskFormat.bytes(finding.alloc - finding.bytes)) is shared with copies elsewhere and would stay.")
                    .foregroundStyle(EbbTheme.muted)
            }
            if !finding.evidence.isEmpty { Text(finding.evidence.prefix(6).joined(separator: " · ")).foregroundStyle(EbbTheme.muted) }
            if let notes = finding.notes, !notes.isEmpty { Text(notes).foregroundStyle(EbbTheme.secondary) }
            ForEach(finding.targets.prefix(50), id: \.path) { target in
                HStack {
                    Text(DiskFormat.bytes(target.bytes)).monospacedDigit().frame(width: 70, alignment: .leading)
                    Text(target.path).font(EbbTheme.mono(10)).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    Spacer()
                    Button { store.reveal(target.path) } label: { Image(systemName: "arrow.up.forward.square") }
                        .accessibilityLabel("Show target in Finder")
                }
            }
            if store.status?.askAvailable == true { AskView(client: store.client, target: ["findingId": finding.id]) }
            if showsNote || !(finding.userNote ?? "").isEmpty {
                NoteEditor(client: store.client, key: "finding:\(finding.id)", initial: finding.userNote ?? "")
            }
            HStack(spacing: 18) {
                Button(ignoring ? "Updating…" : ignored ? "Stop ignoring" : "Ignore these files") {
                    Task { ignoring = true; if await store.ignore(finding, undo: ignored) { ignored.toggle() }; ignoring = false }
                }.disabled(ignoring)
                if !showsNote && (finding.userNote ?? "").isEmpty { Button("Add a note…") { showsNote = true } }
            }.buttonStyle(.borderless).foregroundStyle(EbbTheme.muted)
        }.font(EbbTheme.body(12))
    }
}
