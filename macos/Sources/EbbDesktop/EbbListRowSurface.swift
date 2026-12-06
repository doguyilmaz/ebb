import SwiftUI

struct EbbListRowSurface: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 13.0, *) { content.listRowSeparator(.hidden) }
        else { content }
    }
}
