import SwiftUI

struct BrewPackageDependencies: View {
    let dependencies: [String]
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text("Declared dependencies").font(.system(size: 14, weight: .medium))
                Text(dependencies.count.formatted()).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                Spacer(minLength: 0)
                if dependencies.count > 6 {
                    Button(expanded ? "Show fewer" : "Show all") {
                        EbbMotion.disclose(reduceMotion: reduceMotion) { expanded.toggle() }
                    }.buttonStyle(.borderless).font(.system(size: 13))
                        .accessibilityLabel(expanded ? "Show fewer dependencies" : "Show all \(dependencies.count) dependencies")
                        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 16, alignment: .leading)], alignment: .leading, spacing: 10) {
                ForEach(Array(dependencies.prefix(expanded ? dependencies.count : 6).enumerated()), id: \.offset) { _, name in
                    Text(name).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }.accessibilityElement(children: .contain).accessibilityLabel("Declared dependencies")
            .onChange(of: dependencies) { _ in expanded = false }
    }
}
