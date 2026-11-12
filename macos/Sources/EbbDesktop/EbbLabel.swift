import SwiftUI

struct EbbLabel: View {
    let text: String
    var color: Color = EbbTheme.muted
    var body: some View { Text(text).font(EbbTheme.strong(11)).foregroundStyle(color) }
}
