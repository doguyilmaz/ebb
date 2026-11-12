import AppKit
import SwiftUI

struct ScrollGutterAnchor: NSViewRepresentable {
    func makeNSView(context: Context) -> ScrollGutterNSView { ScrollGutterNSView() }
    func updateNSView(_ view: ScrollGutterNSView, context: Context) { view.configureScrollView() }
}
