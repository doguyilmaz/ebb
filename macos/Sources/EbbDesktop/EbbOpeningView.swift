import SwiftUI

struct EbbOpeningView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 0) {
            EbbOpeningMark(animating: !reduceMotion && scenePhase == .active)
                .frame(width: 192, height: 192).accessibilityHidden(true)
            Text("ebb").font(.system(size: 42, weight: .semibold, design: .rounded))
                .tracking(-1.5).padding(.top, 26)
            Text("Making room for what matters.").font(.system(size: 16))
                .foregroundStyle(EbbTheme.secondary).padding(.top, 8)
            Text("Opening your workspace…").font(.system(size: 13))
                .foregroundStyle(EbbTheme.secondary).padding(.top, 30)
                .accessibilityLabel("Opening ebb. Connecting to the engine on this Mac.")
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(EbbTheme.paper)
    }
}
