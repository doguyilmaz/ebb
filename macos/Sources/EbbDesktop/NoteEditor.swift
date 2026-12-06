import EbbCore
import SwiftUI

struct NoteEditor: View {
    let client: EbbClient?
    let key: String
    let initial: String
    @State private var text = ""
    @State private var saved = ""
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your note").font(EbbTheme.caption.weight(.semibold))
            TextField("Why this stays, when to clean it…", text: $text)
                .textFieldStyle(.roundedBorder).accessibilityLabel("Your note")
            HStack {
                if let error { Text(error).foregroundStyle(EbbTheme.orange) }
                Spacer()
                Button(saving ? "Saving…" : "Save note") { Task { await save() } }
                    .disabled(client == nil || saving || text == saved)
            }
        }.font(EbbTheme.caption)
            .task(id: key) {
                text = initial
                saved = initial
                if let client, let notes: [String: String] = try? await client.get("/notes"), !Task.isCancelled {
                    let value = notes[key] ?? initial
                    if text == saved { text = value }
                    saved = value
                }
            }
    }

    private func save() async {
        guard let client else { return }
        saving = true
        error = nil
        let value = text
        defer { saving = false }
        do {
            let _: EmptyResponse = try await client.post("/notes", body: ["key": key, "text": value])
            saved = value
        } catch { self.error = error.localizedDescription }
    }
}
