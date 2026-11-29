import AppKit
import SwiftUI

struct BrowseHiddenSelection: View {
    let paths: Set<String>
    let uncheck: (String) -> Void
    @State private var presenting = false
    @State private var countAtOpen = 0
    @StateObject private var input = WindowKeyboardInput.State()
    @FocusState private var focused: Bool

    var body: some View {
        if !paths.isEmpty || presenting {
            Button {
                countAtOpen = paths.count
                input.forwardingWindow = NSApp.keyWindow
                input.usesKeyboard = NSApp.currentEvent?.type == .keyDown || NSApp.currentEvent?.type == .keyUp
                presenting = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.square").accessibilityHidden(true)
                    Text(paths.isEmpty ? "All checked items shown" : "\(paths.count.formatted()) outside this list")
                        .monospacedDigit()
                }
                .font(EbbTheme.caption.weight(.medium))
                .padding(.horizontal, 7).frame(height: 26)
            }
            .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, focused: focused))
            .focused($focused).modifier(QuietFocusStyle())
            .foregroundStyle(EbbTheme.tide)
            .help("See checked paths that are outside these results.")
            .accessibilityIdentifier("browse.hidden-selection")
            .onChange(of: presenting) { if !$0 { input.forwardingWindow = nil } }
            .popover(isPresented: $presenting, arrowEdge: .top) {
                BrowseHiddenSelectionPopover(paths: paths, countAtOpen: countAtOpen, input: input, uncheck: uncheck) {
                    presenting = false
                }
            }
        }
    }
}
