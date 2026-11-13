import AppKit
import SwiftUI

enum EbbMotion {
    @MainActor static func disclose(reduceMotion: Bool, _ update: () -> Void) {
        if reduceMotion || NSApp.currentEvent?.type == .keyDown { update() }
        else { withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.18), update) }
    }
}
