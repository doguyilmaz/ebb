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

    // Retire interactive tables immediately so their actions cannot outlive the tab.
    static func enter(reduceMotion: Bool) -> AnyTransition {
        .asymmetric(insertion: swap(reduceMotion: reduceMotion), removal: .identity)
    }

    private static let swapCurve = Animation.easeInOut(duration: fadeDuration)

    static func swapAnimation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : swapCurve
    }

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
