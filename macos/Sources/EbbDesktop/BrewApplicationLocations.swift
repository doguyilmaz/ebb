import SwiftUI

struct BrewApplicationLocations: View {
    let paths: [String]
    let reveal: (String) -> Void
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Application locations").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
            ForEach(expanded ? paths : Array(paths.prefix(3)), id: \.self) { path in
                HStack(spacing: 12) {
                    InstalledAppIcon(path: path, name: URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent, size: 28)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(URL(fileURLWithPath: path).lastPathComponent).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        Text(path).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle).help(path).textSelection(.enabled)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Button { reveal(path) } label: { Image(systemName: "arrow.up.forward.square") }.buttonStyle(.borderless).help("Show in Finder").accessibilityLabel("Show \(URL(fileURLWithPath: path).lastPathComponent) in Finder")
                }
            }
            if paths.count > 3 {
                Button(expanded ? "Show fewer locations" : "Show all \(paths.count) locations") { EbbMotion.disclose(reduceMotion: reduceMotion) { expanded.toggle() } }.buttonStyle(.borderless).font(.system(size: 13))
            }
        }.onChange(of: paths) { _ in expanded = false }
    }
}
