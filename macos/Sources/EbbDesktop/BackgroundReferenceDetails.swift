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
                    Text(reference.applicationPath).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    if let identifier = reference.declaredIdentifier {
                        Text(identifier).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).textSelection(.enabled)
                    }
                    Text(reference.source.explanation).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
