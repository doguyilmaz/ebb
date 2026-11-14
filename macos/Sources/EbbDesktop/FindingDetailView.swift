import EbbCore
import SwiftUI

struct FindingDetailView: View {
    @ObservedObject var store: EbbStore
    let finding: FindingView
    let context: FindingDetailContext
    @State private var ignoring = false
    @State private var ignored: Bool
    @State private var showsNote = false

    init(store: EbbStore, finding: FindingView, context: FindingDetailContext = .inline) {
        self.store = store; self.finding = finding; self.context = context
        _ignored = State(initialValue: finding.ignored)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Why it’s here").font(.system(size: 15, weight: .semibold))
                Text(finding.why).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("After removal").font(.system(size: 15, weight: .semibold))
                Text(finding.impact).foregroundStyle(EbbTheme.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            if let action = finding.actions.first {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: action.kind == "trash" ? "trash" : action.kind == "manual" ? "info.circle" : "wrench.adjustable")
                        .foregroundStyle(EbbTheme.muted).frame(width: 18).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(action.kind == "manual" ? "Handle in the owning app" : action.kind == "trash" ? "Move to Trash" : action.kind == "delete" || action.kind == "empty-trash" ? "Delete permanently" : "Use the app’s cleanup tool").font(.system(size: 14, weight: .medium))
                        if let hint = action.hint, !hint.isEmpty {
                            DisclosureGroup("Action details") {
                                Text(hint).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if finding.alloc > finding.bytes {
                Text("\(DiskFormat.bytes(finding.alloc - finding.bytes)) is shared with copies elsewhere and would stay.")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).fixedSize(horizontal: false, vertical: true)
            }
            if !finding.evidence.isEmpty || !(finding.notes ?? "").isEmpty {
                DisclosureGroup("Evidence & context") {
                    VStack(alignment: .leading, spacing: 10) {
                        if let notes = finding.notes, !notes.isEmpty { Text(notes).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
                        ForEach(Array(finding.evidence.enumerated()), id: \.offset) { _, evidence in
                            Text(evidence).foregroundStyle(EbbTheme.muted).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        }
                    }.padding(.top, 10)
                }
            }
            if context == .inline, !finding.targets.isEmpty {
                DisclosureGroup("\(finding.targets.count.formatted()) recorded locations") {
                    FindingLocationsView(targets: finding.targets, findingID: finding.id, reveal: store.reveal).frame(height: 280).padding(.top, 10)
                }
            }
            if store.status?.askAvailable == true {
                DisclosureGroup("Ask about this") { AskView(client: store.client, target: ["findingId": finding.id]).padding(.top, 12) }
            }
            if context == .inline {
                if showsNote || !(finding.userNote ?? "").isEmpty { NoteEditor(client: store.client, key: "finding:\(finding.id)", initial: finding.userNote ?? "") }
                HStack(spacing: 18) {
                    Button(ignoring ? "Updating…" : ignored ? "Stop ignoring" : "Ignore this item") {
                        let undo = ignored
                        Task { ignoring = true; if await store.ignore(finding, undo: undo) { ignored = !undo }; ignoring = false }
                    }.disabled(ignoring || store.client == nil || store.working)
                    if !showsNote && (finding.userNote ?? "").isEmpty { Button("Add a note…") { showsNote = true } }
                }.buttonStyle(.borderless).foregroundStyle(EbbTheme.muted)
            }
        }.font(.system(size: 14)).frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: finding.ignored) { ignored = $0 }
    }
}
