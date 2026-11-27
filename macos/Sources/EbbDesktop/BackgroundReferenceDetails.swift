import EbbRuntime
import SwiftUI

struct BackgroundReferenceDetails: View {
    let references: [BackgroundApplicationReference]
    var showsSource = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(references, id: \.self) { reference in
                VStack(alignment: .leading, spacing: 6) {
                    if showsSource { Text(reference.source.title).font(.system(size: 14, weight: .medium)) }
                    if case .ambiguousAssociation(_, let paths, let hasMore) = reference {
                        Text("Possible app locations").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        ForEach(paths.indices, id: \.self) { index in
                            location(paths[index])
                        }
                        if hasMore {
                            Text("Showing the first \(paths.count) reported locations.")
                                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        }
                    } else if let path = reference.applicationPath {
                        Text(reference.source == .associatedIdentifier ? "Resolved app location" : "Referenced app location")
                            .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                        location(path)
                    } else {
                        Text("App location unresolved").font(.system(size: 13, weight: .medium))
                    }
                    if let identifier = reference.declaredIdentifier {
                        Text(identifier).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).textSelection(.enabled)
                    }
                    Text(reference.explanation).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func location(_ path: String) -> some View {
        Text(path).font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
    }
}
