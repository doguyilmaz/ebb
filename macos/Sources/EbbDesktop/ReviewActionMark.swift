import SwiftUI

struct ReviewActionMark: View {
    let symbol: String
    let tint: Color

    var body: some View {
        ZStack {
            Circle().fill(tint.opacity(0.09))
            Circle().trim(from: 0.03, to: 0.62)
                .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            Circle().trim(from: 0.66, to: 0.97)
                .stroke(tint.opacity(0.38), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            Image(systemName: symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(tint)
        }
        .frame(width: 36, height: 36)
        .accessibilityHidden(true)
    }
}
