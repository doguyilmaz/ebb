import AppKit
import SwiftUI

enum EbbTheme {
    static let paper = Color(nsColor: .windowBackgroundColor)
    static let panel = Color(nsColor: .controlBackgroundColor)
    static let raised = Color(nsColor: .underPageBackgroundColor)
    static let selected = Color.accentColor.opacity(0.12)
    static let ink = Color.primary
    static let secondary = Color.secondary
    static let muted = Color(nsColor: .secondaryLabelColor)
    static let line = Color(nsColor: .separatorColor).opacity(0.55)
    static let strongLine = Color(nsColor: .separatorColor)
    static let control = Color(nsColor: .tertiaryLabelColor)
    static let tide = Color(nsColor: .systemTeal)
    static let green = Color(nsColor: .systemGreen)
    static let warning = Color(nsColor: .systemOrange)
    static let orange = Color(nsColor: .systemOrange)
    static let paleOrange = Color(nsColor: .systemOrange).opacity(0.1)
    static let palette: [Color] = [.init(nsColor: .systemBlue), .init(nsColor: .systemTeal), .init(nsColor: .systemIndigo), .init(nsColor: .systemOrange), .init(nsColor: .systemPurple), .init(nsColor: .systemGreen), .init(nsColor: .systemPink), .init(nsColor: .systemBrown)]
    static func body(_ size: CGFloat = 13) -> Font { .system(size: max(11, size)) }
    static func strong(_ size: CGFloat = 13) -> Font { .system(size: max(11, size), weight: .semibold) }
    static func medium(_ size: CGFloat = 13) -> Font { .system(size: max(11, size), weight: .medium) }
    static func number(_ size: CGFloat = 28) -> Font { .system(size: size, weight: .semibold, design: .rounded) }
    static func mono(_ size: CGFloat = 11) -> Font { .system(size: max(10.5, size), design: .monospaced) }
}
