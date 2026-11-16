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
                    if let path = reference.applicationPath {
                        Text(reference.source == .associatedIdentifier ? "Resolved app location" : "Referenced app location")
                            .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                        Text(path).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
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
}
