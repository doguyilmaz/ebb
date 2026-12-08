import SwiftUI

struct EbbListSurface: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 13.0, *) { content.scrollContentBackground(.hidden).background(ScrollGutterAnchor().frame(width: 0, height: 0)) }
        else { content.background(ScrollGutterAnchor().frame(width: 0, height: 0)) }
    }
}
