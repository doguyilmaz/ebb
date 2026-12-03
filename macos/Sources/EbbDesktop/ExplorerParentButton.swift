import AppKit
import SwiftUI

struct ExplorerParentButton: View {
    let path: String
    let parent: String?
    let open: (String) -> Void

    var body: some View {
        Button(action: goUp) { Label("Up", systemImage: "arrow.up") }
            .disabled(parent == nil)
            .accessibilityLabel("Parent folder")
            .help("Up one folder (⌘↑)")
            .keyboardShortcut(.upArrow, modifiers: .command)
    }

    private func goUp() {
        guard let parent else { return }
        // SwiftUI handles the shortcut before AppKit delivers keyDown. Route
        // it through the focused map to preserve the branch on arrival.
        if let map = NSApp.keyWindow?.firstResponder as? DiskMapNSView,
           map.readyForInteraction, FilePathKey.matches(map.configuration?.base, path), map.configuration?.canGoUp == true {
            map.goUp(generation: map.generation, keyboard: true)
        } else {
            open(parent)
        }
    }
}
