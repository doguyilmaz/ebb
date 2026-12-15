import SwiftUI

enum AppInspectionEvidencePage: Hashable {
    case files, notes, selectionChanges
}

struct AppInspectionReviewEvidence: View {
    let result: AppInspectionReady
    let focus: FocusState<AppInspectionEvidencePage?>.Binding
    let open: (AppInspectionEvidencePage) -> Void

    var body: some View {
        HStack(spacing: 14) {
            if result.keptCount > 0 {
                link("\(result.keptCount.formatted()) protected", symbol: "lock", page: .files)
            }
            if !result.report.issues.isEmpty || !result.report.complete {
                link(result.report.complete ? "Check notes" : "Partial check", symbol: "exclamationmark.circle", page: .notes)
            }
        }
        .font(EbbTheme.caption.weight(.medium))
    }

    private func link(_ title: String, symbol: String, page: AppInspectionEvidencePage) -> some View {
        Button { open(page) } label: {
            Label(title, systemImage: symbol)
                .foregroundStyle(focus.wrappedValue == page ? EbbTheme.ink : EbbTheme.tide)
        }
        .buttonStyle(.borderless)
        .focused(focus, equals: page)
        .fixedSize()
    }
}
