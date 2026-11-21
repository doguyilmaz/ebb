import EbbCore
import SwiftUI

struct AskView: View {
    let client: EbbClient?
    let target: [String: String]
    @State private var question = ""
    @State private var answer: String?
    @State private var error: String?
    @State private var request: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Ask Claude", systemImage: "sparkles").font(EbbTheme.caption.weight(.semibold))
            HStack {
                TextField("Ask about this…", text: $question).textFieldStyle(.roundedBorder)
                    .onSubmit { ask(question) }
                if request != nil {
                    ProgressView().controlSize(.small)
                    Button("Cancel") { request?.cancel(); request = nil }
                } else {
                    Button("Ask") { ask(question) }.disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            HStack {
                ForEach(["Why is it so big?", "Is it safe to delete?", "How do I keep it smaller?"], id: \.self) { value in
                    Button(value) { question = value; ask(value) }.disabled(request != nil)
                }
            }
            if let error { Text(error).foregroundStyle(EbbTheme.orange) }
            if let answer { Text(.init(answer)).textSelection(.enabled) }
            Text("Sends only metadata to your own Claude.").foregroundStyle(EbbTheme.muted).font(EbbTheme.caption)
        }.font(EbbTheme.caption).onDisappear { request?.cancel() }
    }

    private func ask(_ question: String) {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let client, request == nil, !question.isEmpty else { return }
        error = nil
        request = Task {
            defer { if !Task.isCancelled { request = nil } }
            do {
                var body = target
                body["question"] = question
                let response: AskResponse = try await client.post("/ask", body: body)
                if !Task.isCancelled { answer = response.answer }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
}
