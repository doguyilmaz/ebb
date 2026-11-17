import SwiftUI

struct PreferenceFieldHint: View {
    let hint: String
    let issue: String?

    var body: some View {
        Text(issue ?? hint).font(.system(size: 13))
            .foregroundStyle(issue == nil ? EbbTheme.muted : EbbTheme.orange)
            .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 34, alignment: .topLeading)
    }
}
