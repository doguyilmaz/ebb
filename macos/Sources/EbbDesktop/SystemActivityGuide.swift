import SwiftUI

struct SystemActivityGuide: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("A moment on your Mac").font(.system(size: 18, weight: .semibold))
            Text("Readings update while this page is visible and ebb is active. Up to four minutes stay in this pane; nothing is saved.")
            Text("CPU is the share of your Mac’s total capacity. Process CPU uses one core as 100%, so a busy app can exceed 100%.")
            Text("Disk rates combine reporting storage drivers. Network rates cover the primary interface, including traffic outside ebb. Missing readings appear as —.")
            Text("Processes show resident memory; shared pages may be counted by more than one process. This view doesn’t stop processes or clear memory.")
                .foregroundStyle(EbbTheme.muted)
        }.font(.system(size: 14)).fixedSize(horizontal: false, vertical: true).padding(22).frame(width: 400)
    }
}
