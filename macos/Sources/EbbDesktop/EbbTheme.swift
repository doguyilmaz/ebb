import AppKit
import SwiftUI

enum EbbTheme {
    static let nativePaper = native(0xf3f6fa, 0x121923)
    static let nativePanel = native(0xffffff, 0x1b2533)
    static let nativeTide = native(0x078276, 0x49d4b2)
    static let nativeOrange = native(0xac5928, 0xf0a074)
    static let nativeLine = native(0xdce4ef, 0x2c394a)
    static let nativeRaised = native(0xeaf0f7, 0x243245)
    static let nativeBlue = native(0x356acb, 0x76acff)
    static let paper = Color(nsColor: nativePaper)
    static let panel = Color(nsColor: nativePanel)
    static let raised = Color(nsColor: nativeRaised)
    static let selected = color(0xe4efff, 0x243c5d)
    static let ink = Color.primary
    static let secondary = Color.secondary
    static let muted = color(0x64748b, 0x9baabd)
    static let line = Color(nsColor: nativeLine)
    static let strongLine = color(0xc3cede, 0x40516a)
    static let control = color(0x97a6ba, 0x65768e)
    static let tide = Color(nsColor: nativeTide)
    static let green = tide
    static let warning = color(0xa76813, 0xf0b86b)
    static let orange = Color(nsColor: nativeOrange)
    static let danger = color(0xb42335, 0xd23b4c)
    static let actionInk = color(0xffffff, 0x11212b)
    static let paleOrange = warning.opacity(0.1)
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

    private static func color(_ light: UInt32, _ dark: UInt32) -> Color { Color(nsColor: native(light, dark)) }
    private static func native(_ light: UInt32, _ dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255, alpha: 1)
        }
    }
}
