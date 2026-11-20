import AppKit
import SwiftUI

enum EbbTheme {
    static let nativePaper = system { dark in dark ? .controlBackgroundColor : shade(.controlBackgroundColor, 0.035, of: .black) }
    static let nativePanel = system { dark in dark ? shade(.controlBackgroundColor, 0.04, of: .white) : .controlBackgroundColor }
    static let nativeRaised = system { dark in dark ? shade(.controlBackgroundColor, 0.09, of: .white) : shade(.controlBackgroundColor, 0.06, of: .black) }
    static let nativeLine = system { dark in dark ? shade(.controlBackgroundColor, 0.12, of: .white) : shade(.controlBackgroundColor, 0.13, of: .black) }
    static let nativeTide = native(0x0d786a, 0x52bba2)
    static let nativeTideFill = native(0x0d786a, 0x1b7e6d)
    static let nativeWarning = native(0xad5416, 0xe29a5c)
    static let nativeWarningFill = native(0xad5416, 0xa85417)
    static let nativeOrange = nativeWarning
    static let nativeBlue = native(0x356acb, 0x76acff)
    static let paper = Color(nsColor: nativePaper)
    static let panel = Color(nsColor: nativePanel)
    static let raised = Color(nsColor: nativeRaised)
    static let ink = Color.primary
    static let secondary = Color.secondary
    static let muted = color(0x6e6e73, 0x98989f)
    static let line = Color(nsColor: nativeLine)
    static let control = Color(nsColor: .tertiaryLabelColor)
    static let tide = Color(nsColor: nativeTide)
    static let tideFill = Color(nsColor: nativeTideFill)
    static let selected = tide.opacity(0.12)
    static let hover = Color.primary.opacity(0.05)
    static let pressed = Color.primary.opacity(0.09)
    static let green = tide
    static let warning = Color(nsColor: nativeWarning)
    static let warningFill = Color(nsColor: nativeWarningFill)
    static let orange = warning
    static let danger = color(0xb42335, 0xd23b4c)
    static let actionInk = Color.white
    static let blue = Color(nsColor: nativeBlue)
    static let violet = color(0x7260c1, 0xb1a0ff)
    static let rose = color(0xcc667f, 0xf18fa6)
    static let nativePalette = [native(0x5d8be9, 0x79abff), native(0x37a99d, 0x58cdb9), native(0x9380d7, 0xb09beb), native(0xd7a15b, 0xeab878), native(0xd77e94, 0xf19bb0), native(0x64a7bc, 0x81c6d9), native(0x89ad73, 0xadc993), native(0x8193b0, 0xa2b2ce)]
    static let palette = nativePalette.map { Color(nsColor: $0) }
    static func body(_ size: CGFloat = 14) -> Font { .system(size: max(13, size)) }
    static func strong(_ size: CGFloat = 14) -> Font { .system(size: max(13, size), weight: .semibold) }
    static func medium(_ size: CGFloat = 14) -> Font { .system(size: max(13, size), weight: .medium) }
    static func number(_ size: CGFloat = 28) -> Font { .system(size: size, weight: .medium) }
    static func mono(_ size: CGFloat = 12) -> Font { .system(size: max(12, size), design: .monospaced) }

    static func ageColor(modified: Int64?, now: Double) -> Color { Color(nsColor: nativeAgeColor(modified: modified, now: now)) }
    static func nativeAgeColor(modified: Int64?, now: Double) -> NSColor {
        guard let modified, modified > 0 else { return .tertiaryLabelColor }
        let days = max(0, (now - Double(modified)) / 86_400)
        let old = min(1, log10(days + 1) / log10(731))
        return NSColor(name: nil) { appearance in
            var resolved = NSColor.systemTeal
            appearance.performAsCurrentDrawingAppearance {
                resolved = nativePalette[1].blended(withFraction: 0.65 * (1 - old), of: nativePanel) ?? nativePalette[1]
            }
            return resolved
        }
    }

    static func resolved(_ color: NSColor, dark: Bool) -> NSColor {
        var result = color
        NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance { result = color.usingColorSpace(.sRGB) ?? color }
        return result
    }

    private static func color(_ light: UInt32, _ dark: UInt32) -> Color { Color(nsColor: native(light, dark)) }
    private static func native(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let value = isDark(appearance) ? dark : light
            return NSColor(srgbRed: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255, alpha: 1)
        }
    }
    private static func system(_ resolve: @escaping @Sendable (Bool) -> NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            var resolved = NSColor.windowBackgroundColor
            appearance.performAsCurrentDrawingAppearance { resolved = resolve(isDark(appearance)).usingColorSpace(.sRGB) ?? resolved }
            return resolved
        }
    }
    private static func shade(_ base: NSColor, _ fraction: CGFloat, of overlay: NSColor) -> NSColor {
        let resolved = base.usingColorSpace(.sRGB) ?? base
        return resolved.blended(withFraction: fraction, of: overlay) ?? resolved
    }
    private static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.darkAqua, .aqua, .accessibilityHighContrastDarkAqua, .accessibilityHighContrastAqua]).map { $0 == .darkAqua || $0 == .accessibilityHighContrastDarkAqua } ?? false
    }
}
