import SwiftUI

struct AppUpdatesStart: View {
    let readTitle: String
    let canRead: Bool
    let canRefresh: Bool
    let read: () -> Void
    let refresh: () -> Void

    var body: some View {
        GeometryReader { viewport in
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "square.stack.3d.up")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(EbbTheme.tide).accessibilityHidden(true)
                if viewport.size.width >= 720 {
                    VStack(alignment: .leading, spacing: 0) {
                        columns(.firstTextBaseline) { installedTitle } right: { availableTitle }
                        columns(.top) { installedMessage } right: { availableMessage }
                            .padding(.top, 8)
                        columns(.center) { readButton } right: { refreshButton }
                            .padding(.top, 18)
                    }
                    .overlay(alignment: .leading) {
                        Rectangle().fill(EbbTheme.line).frame(width: 1)
                            .padding(.leading, 360).allowsHitTesting(false).accessibilityHidden(true)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        installedTitle
                        installedMessage
                        readButton.padding(.top, 6)
                        WorkspaceDivider().padding(.vertical, 10)
                        availableTitle
                        availableMessage
                        refreshButton.padding(.top, 6)
                    }.frame(maxWidth: 380, alignment: .leading)
                }
            }
            .padding(.horizontal, 28)
            .frame(width: viewport.size.width, height: viewport.size.height)
        }
    }

    private func columns<Left: View, Right: View>(_ alignment: VerticalAlignment, @ViewBuilder left: () -> Left,
                                                  @ViewBuilder right: () -> Right) -> some View {
        HStack(alignment: alignment, spacing: 60) {
            left().frame(width: 330, alignment: .leading)
            right().frame(width: 260, alignment: .leading)
        }
    }

    private var installedTitle: some View {
        Text("Installed on this Mac").font(EbbTheme.display).accessibilityAddTraits(.isHeader)
    }
    private var availableTitle: some View {
        Text("Available updates").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
    }
    private var installedMessage: some View {
        message("See the apps Homebrew manages and their installed versions. Homebrew may fetch missing package details.")
    }
    private var availableMessage: some View {
        message("Review a catalog refresh to get the latest versions from your Homebrew sources.")
    }
    private func message(_ text: String) -> some View {
        Text(text).font(EbbTheme.body).foregroundStyle(EbbTheme.secondary).lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }
    private var readButton: some View {
        Button(readTitle, action: read).buttonStyle(EbbButtonStyle(tone: .primary)).controlSize(.large).disabled(!canRead)
    }
    private var refreshButton: some View {
        Button("Check for updates…", action: refresh).buttonStyle(EbbButtonStyle()).controlSize(.large).disabled(!canRefresh)
    }
}
