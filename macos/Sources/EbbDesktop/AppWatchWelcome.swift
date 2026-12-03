import SwiftUI

struct AppWatchWelcome: View {
    let startSession: () -> Void
    let startEveryLaunch: () -> Void

    var body: some View {
        GeometryReader { viewport in
            HStack(spacing: 36) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Watch for leftover files")
                        .font(EbbTheme.display).accessibilityAddTraits(.isHeader)
                    Text("When an app disappears from a watched folder, ebb lists it here. Choose which of its files to review before moving anything to Trash.")
                        .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                    HStack(spacing: 12) {
                        Button("Watch this session", action: startSession)
                            .buttonStyle(EbbButtonStyle(tone: .primary))
                        Button("Watch on every launch", action: startEveryLaunch)
                            .buttonStyle(EbbButtonStyle())
                    }.fixedSize().padding(.top, 22)
                    Label("Watching runs while ebb is open.", systemImage: "clock")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).padding(.top, 12)
                }.frame(maxWidth: 420, alignment: .leading)

                if viewport.size.width >= 780 {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Example file review").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                        WorkspaceDivider()
                        example("App cache", detail: "Choose files to review", symbol: "folder", color: EbbTheme.tide)
                        example("Shared app data", detail: "Kept for other apps", symbol: "lock", color: EbbTheme.secondary)
                    }.frame(width: 196, alignment: .leading)
                        .padding(.leading, 24)
                        .overlay(alignment: .leading) { Rectangle().fill(EbbTheme.line).frame(width: 1) }
                }
            }
            .padding(.horizontal, 28)
            .frame(width: viewport.size.width, height: viewport.size.height)
        }
    }

    private func example(_ title: String, detail: String, symbol: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(EbbTheme.body.weight(.medium))
                Text(detail).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }
        }.accessibilityElement(children: .combine)
    }
}
