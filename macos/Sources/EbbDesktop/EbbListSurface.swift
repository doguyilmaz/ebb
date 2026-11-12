import SwiftUI

struct EbbListSurface: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 13.0, *) { content.scrollContentBackground(.hidden) }
        else { content }
    }
}
