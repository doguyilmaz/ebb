import SwiftUI

struct EbbBadge: View {
    let text: String
    var color: Color = EbbTheme.muted
    private var label: String {
        ["regenerable": "App-generated", "caution": "Review first", "user-data": "Personal files", "userdata": "Personal files", "system": "Managed by macOS"][text] ?? text
    }
    private var tone: Color {
        switch text {
        case "regenerable": EbbTheme.green
        case "caution": EbbTheme.warning
        case "user-data", "userdata", "system": EbbTheme.rose
        default: color
        }
    }
    private var icon: String? {
        switch text.lowercased() {
        case "regenerable": "arrow.clockwise"
        case "caution", "low on space", "failed", "refused": "exclamationmark.circle"
        case "system": "lock"
        case "done", "saved", "restored": "checkmark.circle"
        default: nil
        }
    }
    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 13)).accessibilityHidden(true) }
            Text(label).font(EbbTheme.body(11))
        }.padding(.horizontal, 7).padding(.vertical, 3)
            .foregroundStyle(tone).background(tone.opacity(0.09)).clipShape(Capsule()).fixedSize()
    }
}
