import AppKit
import SwiftUI

enum EbbTheme {
    @MainActor private static var listSymbols: [String: NSImage] = [:]

    @MainActor static func listSymbol(_ name: String) -> NSImage? {
        if let image = listSymbols[name] { return image }
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        listSymbols[name] = image
        return image
    }

    static let nativePaper = system { dark in dark ? .controlBackgroundColor : shade(.controlBackgroundColor, 0.035, of: .black) }
    static let nativePanel = system { dark in dark ? shade(.controlBackgroundColor, 0.04, of: .white) : .controlBackgroundColor }
    static let nativeRaised = system { dark in dark ? shade(.controlBackgroundColor, 0.09, of: .white) : shade(.controlBackgroundColor, 0.06, of: .black) }
    static let nativeLine = system { dark in dark ? shade(.controlBackgroundColor, 0.12, of: .white) : shade(.controlBackgroundColor, 0.13, of: .black) }
    static let nativeTide = native(0x0d786a, 0x52bba2)
    static let nativeTideFill = native(0x0d786a, 0x1b7e6d)
    static let nativeWarning = native(0xad5416, 0xe29a5c)
    static let nativeWarningFill = native(0xad5416, 0xa85417)
    static let nativeOrange = nativeWarning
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
    static let rose = color(0xcc667f, 0xf18fa6)
    static let nativePalette = [native(0x5d8be9, 0x79abff), native(0x37a99d, 0x58cdb9), native(0x9380d7, 0xb09beb), native(0xd7a15b, 0xeab878), native(0xd77e94, 0xf19bb0), native(0x64a7bc, 0x81c6d9), native(0x89ad73, 0xadc993), native(0x8193b0, 0xa2b2ce)]
    static let palette = nativePalette.map { Color(nsColor: $0) }
    private static let rectangularMapPalette = [
        native(0x168e88, 0x38dac1), native(0x4776dc, 0x668eff), native(0x8862d8, 0xac8afa),
        native(0xd88040, 0xffab64), native(0xd6577f, 0xf47da4), native(0x2696b8, 0x55ccec),
        native(0x5a9d65, 0x80d396), native(0x695fcf, 0x8c8eff), native(0xd56556, 0xff856f),
        native(0xb18b26, 0xeec667), native(0x2489b5, 0x66b3ff), native(0x19967b, 0x3fcbb6)
    ]
    static let display = Font.system(size: 28, weight: .medium)
    static let title = Font.system(size: 22, weight: .semibold)
    static let heading = Font.system(size: 16, weight: .semibold)
    static let body = Font.system(size: 14)
    static let caption = Font.system(size: 13)
    static let mono = Font.system(size: 13, design: .monospaced)
    static let number = Font.system(size: 24, weight: .medium).monospacedDigit()

    static func nativeMapBranchColor(_ index: Int, mode: ExplorerMode) -> NSColor {
        let colors = mode == .treemap || mode == .icicle ? rectangularMapPalette : nativePalette
        return colors[index % colors.count]
    }

    // Upper bounds in days, matching the saved scan's age distribution.
    static let ageCuts = [7, 30, 91, 365, 730]
    static let ageSwatches: [NSColor] = (0...ageCuts.count).map { index in
        let amount = 0.22 + 0.78 * Double(index) / Double(ageCuts.count)
        func mix(_ background: UInt32, _ tide: UInt32) -> UInt32 {
            var rgb: UInt32 = 0
            for shift in [16, 8, 0] {
                let start = Double((background >> shift) & 255)
                let end = Double((tide >> shift) & 255)
                rgb |= UInt32((start + (end - start) * amount).rounded()) << shift
            }
            return rgb
        }
        return native(mix(0xffffff, 0x0b7f8a), mix(0x141416, 0x3cc4cd))
    }
    private static let undated = native(0xb8b8b4, 0x46464c)

    static func nativeAgeColor(modified: Int64?, now: Double) -> NSColor {
        guard let modified, modified > 0, now.isFinite, now > 0 else { return undated }
        let days = (now - Double(modified)) / 86_400
        return ageSwatches[ageCuts.firstIndex { days < Double($0) } ?? ageCuts.count]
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
