import EbbCore
import SwiftUI

struct AppOtherInstallationsButton: View {
    let installations: [ApplicationRelatedMatch]
    var showsKeyboardFocus = false
    @State private var showing = false
    @FocusState private var focused: Bool

    var body: some View {
        Button {
            showing = true
        } label: {
            HStack(spacing: 5) {
                Text("Other installs").font(EbbTheme.caption.weight(.medium))
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 6)
            .frame(height: 22)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 5, focused: showsKeyboardFocus && focused))
        .focused($focused)
        .modifier(QuietFocusStyle())
        .foregroundStyle(EbbTheme.tide)
        .fixedSize()
        .help("Show other installations with the same app identifier")
        .accessibilityIdentifier("apps.other-installations")
        .popover(isPresented: $showing, arrowEdge: .bottom) {
            AppOtherInstallationsContent(installations: installations)
                .onExitCommand { showing = false }
        }
    }
}

struct AppOtherInstallationsContent: View {
    let installations: [ApplicationRelatedMatch]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Other installations").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
            Text("These app bundles are outside this review.")
                .font(EbbTheme.body)
                .foregroundStyle(EbbTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            WorkspaceScrollView {
                AppOtherInstallationsList(installations: installations)
            }.frame(height: min(CGFloat(installations.count) * 66, 240))
        }
        .foregroundStyle(EbbTheme.ink)
        .padding(16)
        .frame(width: 390, alignment: .leading)
        .background(EbbTheme.paper)
    }
}

struct AppOtherInstallationsList: View {
    let installations: [ApplicationRelatedMatch]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(installations, id: \.path) { installation in
                AppRecordedEvidenceValue(title: installation.name, value: installation.path,
                                         copyTitle: "Copy location for \(installation.path)")
                    .padding(.vertical, 4)
                if installation.path != installations.last?.path {
                    Divider()
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
