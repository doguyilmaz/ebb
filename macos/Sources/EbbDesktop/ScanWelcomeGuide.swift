import SwiftUI

struct ScanWelcomeGuide: View {
    private static let mark = EbbBrandMark.image(size: 188, bands: true, monochrome: false)
    private let surface = Color(red: 0.065, green: 0.105, blue: 0.13)
    private let copy = Color(red: 0.75, green: 0.81, blue: 0.84)
    private let line = Color.white.opacity(0.13)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                RadialGradient(colors: [Color(red: 0.10, green: 0.22, blue: 0.25), surface],
                               center: .center, startRadius: 22, endRadius: 152)
                Circle().strokeBorder(line, lineWidth: 1).frame(width: 220, height: 220)
                Circle().strokeBorder(line.opacity(0.65), lineWidth: 1).frame(width: 247, height: 247)
                Image(nsImage: Self.mark).frame(width: 188, height: 188)
            }
            .frame(height: 226).clipped().accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                Text("After the scan")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(copy).accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 12)
                step("Explore your storage", "See which folders and files take up space.", symbol: "chart.pie")
                Rectangle().fill(line).frame(height: 1).padding(.vertical, 11).accessibilityHidden(true)
                step("Review what could go", "See each file and action before you confirm.", symbol: "checklist")
            }
            .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 24)
        }
        .frame(width: 392)
        .background(surface)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18).strokeBorder(line, lineWidth: 1).allowsHitTesting(false)
        }
    }

    private func step(_ title: String, _ description: String, symbol: String) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color(red: 0.44, green: 0.85, blue: 0.76))
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(EbbTheme.heading).foregroundStyle(.white)
                Text(description).font(EbbTheme.caption).foregroundStyle(copy)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
