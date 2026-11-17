import SwiftUI

struct DuplicatesView: View {
    @ObservedObject var store: EbbStore
    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Duplicates").font(.system(size: 24, weight: .semibold))
                    Spacer(minLength: 16)
                    Picker("Comparison kind", selection: $store.duplicateMode) {
                        Text("Exact copies").tag(DuplicateMode.exact)
                        Text("Similar images").tag(DuplicateMode.images)
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 260)
                }.frame(height: 32)
                Text(store.duplicateMode == .exact ? "Identical content. Compare the copies, then choose what stays." : "Start with a photo. Explore the images that look closest to it.")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(1)
            }.padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 14)
            if store.duplicateMode == .exact { ExactDuplicatesView(store: store) }
            else { SimilarImagesView(store: store, choices: store.imageChoices) }
        }
    }
}
