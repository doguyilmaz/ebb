import EbbRuntime
import SwiftUI

struct DuplicatePreviewPageControls: View {
    @ObservedObject var preview: DuplicatePreviewState
    let role: String
    var linkedRead = false
    let changePage: (Int) -> Void
    @State private var input = "1"
    @State private var invalid = false
    private var changingPage: Bool { linkedRead || (preview.isLoading && !preview.isLoadingDetail) }

    var body: some View {
        HStack(spacing: 8) {
            Button { changePage(preview.pageNumber - 1) } label: { Image(systemName: "chevron.left") }
                .disabled(changingPage || preview.pageNumber <= 1).accessibilityLabel("Previous PDF page · \(role)")
            Text("Page").foregroundStyle(EbbTheme.secondary)
            TextField("Page", text: $input).textFieldStyle(.roundedBorder).multilineTextAlignment(.center)
                .frame(width: 44).disabled(changingPage)
                .accessibilityLabel("PDF page number · \(role) · 1 to \(preview.pageCount ?? 1)")
                .onSubmit {
                    guard let number = Int(input.trimmingCharacters(in: .whitespacesAndNewlines)), let count = preview.pageCount,
                          (1...count).contains(number) else { invalid = true; return }
                    invalid = false
                    input = String(preview.pageNumber)
                    changePage(number)
                }
                .help(invalid ? "Enter a page from 1 to \(preview.pageCount ?? 1)" : "Enter a page number and press Return")
            Text("of \(preview.pageCount ?? 1)").foregroundStyle(EbbTheme.secondary).monospacedDigit()
            Button { changePage(preview.pageNumber + 1) } label: { Image(systemName: "chevron.right") }
                .disabled(changingPage || preview.pageNumber >= (preview.pageCount ?? 1)).accessibilityLabel("Next PDF page · \(role)")
            Group {
                if invalid {
                    Image(systemName: "exclamationmark.circle").foregroundStyle(EbbTheme.orange)
                        .accessibilityLabel("Page number is outside the document")
                } else { Color.clear.accessibilityHidden(true) }
            }.frame(width: 14)
        }.buttonStyle(.borderless).font(.system(size: 12)).controlSize(.small).frame(height: 24)
            .onAppear { input = String(preview.pageNumber) }
            .onChange(of: preview.pageNumber) { value in input = String(value); invalid = false }
    }
}
