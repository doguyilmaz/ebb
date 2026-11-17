import EbbRuntime
import SwiftUI

struct MaintenanceTaskCard: View {
    let kind: MaintenanceKind
    let phase: MaintenancePhase
    var preparing = false
    var failureTitle = "The request couldn’t be completed."
    let scope: String
    var scopeHelp = ""
    let actionTitle: String
    let disabled: Bool
    let action: () -> Void
    let stop: () -> Void

    private var isFinder: Bool { kind == .finderPreviews }
    private var tint: Color { isFinder ? EbbTheme.blue : EbbTheme.violet }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: isFinder ? "photo.on.rectangle.angled" : "magnifyingglass")
                    .font(.system(size: 21, weight: .medium)).foregroundStyle(tint)
                    .frame(width: 44, height: 44)
                    .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
                Text(isFinder ? "Finder previews" : "Spotlight search")
                    .font(.system(size: 20, weight: .semibold)).lineLimit(1)
            }
            Text(isFinder ? "Refresh missing thumbnails and Quick Look previews." : "Ask Spotlight to reread a folder with missing or outdated search results.")
                .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).frame(height: 44, alignment: .topLeading)
            Label(scope, systemImage: isFinder ? "photo.stack" : "folder")
                .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                .lineLimit(1).truncationMode(.middle).help(scopeHelp)
                .frame(maxWidth: .infinity, alignment: .leading).frame(height: 22, alignment: .leading)
            Divider()
            MaintenanceTaskStatus(phase: phase, kind: kind, preparing: preparing, failureTitle: failureTitle, stop: stop)
            Button(actionTitle, action: action).disabled(disabled)
                .controlSize(.large).frame(height: 32)
        }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(isFinder ? "Finder previews" : "Spotlight search")
    }
}
