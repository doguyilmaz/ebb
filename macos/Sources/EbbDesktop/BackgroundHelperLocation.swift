import SwiftUI

/// A compact location summary; the complete recorded path remains selectable
/// and available in help, without allowing long paths to dominate the inspector.
struct BackgroundHelperLocation: View {
    let title: String
    let path: String
    let symbol: String
    let reveal: (String) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 20, weight: .regular))
                .foregroundStyle(EbbTheme.secondary).frame(width: 26, height: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                Text(URL(fileURLWithPath: path).lastPathComponent)
                    .font(.system(size: 15, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Text(path).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(path)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button { reveal(path) } label: { Image(systemName: "arrow.up.forward.square") }
                .buttonStyle(.borderless).accessibilityLabel("Show \(title.lowercased()) in Finder")
                .help("Show \(path) in Finder")
                .disabled(!path.hasPrefix("/"))
        }.frame(minHeight: 70, alignment: .top).accessibilityElement(children: .contain)
    }
}
