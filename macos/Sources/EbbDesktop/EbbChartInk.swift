import AppKit
import SwiftUI

enum EbbChartInk {
    static func color(on fill: Color, scheme: ColorScheme) -> Color {
        guard let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua) else { return EbbTheme.ink }
        var result = Color.white
        appearance.performAsCurrentDrawingAppearance {
            guard let rgb = NSColor(fill).usingColorSpace(.sRGB), let background = NSColor(EbbTheme.panel).usingColorSpace(.sRGB) else { return }
            let alpha = rgb.alphaComponent
            let channels = [rgb.redComponent * alpha + background.redComponent * (1 - alpha), rgb.greenComponent * alpha + background.greenComponent * (1 - alpha), rgb.blueComponent * alpha + background.blueComponent * (1 - alpha)]
            let linear = channels.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            let luminance = linear[0] * 0.2126 + linear[1] * 0.7152 + linear[2] * 0.0722
            result = 1.05 / (luminance + 0.05) >= (luminance + 0.05) / 0.058 ? .white : Color(red: 0.043, green: 0.09, blue: 0.125)
        }
        return result
    }
}
