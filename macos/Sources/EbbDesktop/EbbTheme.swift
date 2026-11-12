import AppKit
import SwiftUI

// Mirrors ui/src/styles/tokens.css; colour has the same meaning in both clients.
enum EbbTheme {
    static let paper = color(0xf3f3f2, 0x0c0c0e)
    static let panel = color(0xffffff, 0x141416)
    static let raised = color(0xf6f6f5, 0x19191c)
    static let selected = color(0xececea, 0x222226)
    static let ink = color(0x17171a, 0xededef)
    static let secondary = color(0x4f4f57, 0xa7a7ae)
    static let muted = color(0x6a6a72, 0x8c8c94)
    static let line = color(0xe4e4e1, 0x232327)
    static let strongLine = color(0xd2d2ce, 0x323237)
    static let control = color(0x9b9b96, 0x6c6c74)
    static let tide = color(0x0b7f8a, 0x3cc4cd)
    static let green = color(0x12863f, 0x3bc46d)
    static let warning = color(0x985b00, 0xf0ae4c)
    static let orange = color(0xc2532a, 0xf08a62)
    static let paleOrange = color(0xfaf0dc, 0x2f2412)
    static let palette = [color(0x2a78d6, 0x3987e5), color(0xeb6834, 0xd95926), color(0x1baf7a, 0x199e70), color(0xeda100, 0xc98500), color(0xe87ba4, 0xd55181), color(0x008300, 0x008300), color(0x6250d6, 0x9085e9), color(0xe34948, 0xe66767)]
    static func body(_ size: CGFloat = 13) -> Font { .custom("IBMPlexSans", size: size) }
    static func strong(_ size: CGFloat = 13) -> Font { .custom("IBMPlexSans-SemiBold", size: size) }
    static func medium(_ size: CGFloat = 13) -> Font { .custom("IBMPlexSans-Medium", size: size) }
    static func number(_ size: CGFloat = 28) -> Font { .custom("IBMPlexSans-SemiBold", size: size) }
    static func mono(_ size: CGFloat = 11) -> Font { .custom("IBMPlexMono", size: size) }

    private static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255, alpha: 1)
        })
    }
}
