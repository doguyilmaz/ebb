import SwiftUI

struct PlanPathSpelling: View {
    let path: String
    let label: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.map { $0 + " · Path spelling (UTF-8)" } ?? "Path spelling (UTF-8)")
                .font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.secondary)
            Text(verbatim: FilePathKey(path: path).encodedSpelling)
                .font(EbbTheme.mono).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
