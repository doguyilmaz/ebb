import EbbRuntime
import SwiftUI

struct PDFComparisonPageStrip: View {
    let pageCount: Int
    let page: Int
    let differences: PDFPageDifferences?
    var status: String?
    var failure: PDFComparisonPreviewState.Failure?
    var retry: (() -> Void)?
    let selectPage: (Int) -> Void
    @FocusState private var focusedPage: Int?

    var body: some View {
        let scores = differences?.scores ?? []
        let maximum = scores.max() ?? 0
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Page changes").font(EbbTheme.caption.weight(.semibold))
                if let failure, failure.canRetry, let retry {
                    Button("Retry page \(failure.request.page)", action: retry).buttonStyle(.borderless)
                        .font(.system(size: 11)).foregroundStyle(EbbTheme.tide).help(failure.message)
                } else {
                    Text(failure == nil ? status ?? caption(maximum: maximum) : "Search again to preview")
                        .font(.system(size: 11)).foregroundStyle(failure == nil ? EbbTheme.secondary : EbbTheme.warning)
                        .lineLimit(1).minimumScaleFactor(0.85).help(failure?.message ?? "")
                }
            }
            .frame(width: 135, alignment: .leading)
            HStack(spacing: 3) {
                ForEach(1...pageCount, id: \.self) { number in
                    let score = scores.indices.contains(number - 1) ? scores[number - 1] : nil
                    let relative = maximum > 0 ? CGFloat((score ?? 0) / maximum) : 0
                    let value = accessibilityValue(number: number, relative: relative, score: score)
                    Button { selectPage(number) } label: {
                        VStack(spacing: 3) {
                            Text(number.formatted()).font(.system(size: 11, weight: number == page ? .semibold : .regular))
                                .monospacedDigit().lineLimit(1)
                            ZStack(alignment: .bottom) {
                                Capsule().fill(EbbTheme.line).frame(width: 9, height: 2)
                                if relative > 0 {
                                    Capsule().fill(EbbTheme.tide).frame(width: 9, height: max(2, relative * 9))
                                }
                            }.frame(height: 9, alignment: .bottom).accessibilityHidden(true)
                        }.frame(maxWidth: 32).frame(height: 31)
                    }
                    .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 5, selected: page == number, tint: EbbTheme.tide,
                                                       showsBorder: true, focused: focusedPage == number))
                    .focused($focusedPage, equals: number)
                    .help("Page \(number) · \(value)")
                    .accessibilityLabel("Show page \(number) in both PDFs")
                    .accessibilityValue(value)
                    .accessibilityAddTraits(page == number ? .isSelected : [])
                    .accessibilityIdentifier("pdf.comparison.page.\(number)")
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9).frame(height: 41)
        .background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain).accessibilityLabel("PDF page changes")
    }

    private func caption(maximum: Float) -> String {
        if differences == nil { return "Select a comparison" }
        return maximum > 0 ? "Taller means more change" : "No measured difference"
    }

    private func accessibilityValue(number: Int, relative: CGFloat, score: Float?) -> String {
        guard let score else { return "No comparison" }
        if score == 0 { return "No measured visual difference" }
        if differences?.largestDifferencePage == number { return "Largest measured visual difference" }
        return "Relative visual change \(Double(relative).formatted(.percent.precision(.fractionLength(1))))"
    }
}
