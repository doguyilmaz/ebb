import SwiftUI

struct DuplicatesView: View {
    @ObservedObject var store: EbbStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Duplicates").font(EbbTheme.title)
                    Spacer(minLength: 16)
                    EbbSegmentedControl(label: "Comparison kind", selection: $store.duplicateMode,
                                        options: DuplicateMode.allCases, title: \.title)
                        .frame(width: 366)
                }.frame(height: 32)
                Text(store.duplicateMode.detail)
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
            }.padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 14)
            ZStack {
                comparison.id(store.duplicateMode).transition(EbbMotion.enter(reduceMotion: reduceMotion))
            }
        }
    }

    @ViewBuilder private var comparison: some View {
        switch store.duplicateMode {
        case .exact: ExactDuplicatesView(store: store)
        case .images: SimilarImagesView(store: store, choices: store.imageChoices, owner: store.imageSearch)
        case .pdfs: SimilarImagesView(store: store, choices: store.pdfChoices, owner: store.pdfSearch, kind: .pdf)
        }
    }
}
