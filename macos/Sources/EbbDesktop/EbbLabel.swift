import SwiftUI

struct EbbLabel: View {
    let text: String
    var color: Color = EbbTheme.muted
    var body: some View { Text(text).font(EbbTheme.caption.weight(.semibold)).foregroundStyle(color) }
}
