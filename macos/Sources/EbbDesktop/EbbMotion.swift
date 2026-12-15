import AppKit
import QuartzCore
import SwiftUI

enum EbbMotion {
    static let fadeDuration = 0.16
    static var timingFunction: CAMediaTimingFunction { CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1) }
    static let fadeCurve = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.16)
    static let discloseCurve = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.18)
    static let morphCurve = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.22)

    // Scope motion to the replaced surface. Child lists and charts lay out at their final size.
    static func swap(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .identity : .opacity.animation(swapCurve)
    }

    // Retire the old page immediately. The first frame of the new page must already be legible.
    @MainActor static func enter(reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion, NSApp?.currentEvent?.type != .keyDown else { return .identity }
        let entrance = AnyTransition.modifier(active: PageOpacity(value: 0.84), identity: PageOpacity(value: 1))
        return .asymmetric(insertion: entrance.animation(fadeCurve), removal: .identity)
    }

    private struct PageOpacity: ViewModifier {
        let value: Double
        func body(content: Content) -> some View { content.opacity(value) }
    }

    private static let swapCurve = Animation.easeInOut(duration: fadeDuration)

    static func fade(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : fadeCurve
    }

    static func disclose(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : discloseCurve
    }

    static func morph(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : morphCurve
    }

    @MainActor static func fade(reduceMotion: Bool, _ update: () -> Void) {
        if reduceMotion { update() }
        else { withAnimation(fadeCurve, update) }
    }

    @MainActor static func disclose(reduceMotion: Bool, _ update: () -> Void) {
        if reduceMotion || NSApp.currentEvent?.type == .keyDown { update() }
        else { withAnimation(discloseCurve, update) }
    }

    @MainActor static func morph(reduceMotion: Bool, _ update: () -> Void) {
        if reduceMotion { update() }
        else { withAnimation(morphCurve, update) }
    }
}
