import EbbCore
import SwiftUI

struct ExplorerChartFooter: View {
    let root: DiskNode?
    let path: String
    let mode: ExplorerMode
    let unique: Bool
    let age: Bool
    let now: Double
    let parent: String?
    let hover: DiskMapHoverState
    let open: (String) -> Void

    var body: some View {
        HStack(spacing: 14) {
            if let root {
                DiskMapCaption(configuration: DiskMapConfiguration(root: root, base: path, mode: mode, unique: unique, age: age, now: now, canGoUp: parent != nil, reduceMotion: true), state: hover)
                    .frame(maxWidth: .infinity).frame(height: 36)
            } else {
                Spacer(minLength: 0)
            }
            VStack(alignment: .trailing, spacing: 5) {
                Text(unique ? "Unique data" : "On-disk size")
                if age {
                    HStack(spacing: 6) {
                        Circle().fill(EbbTheme.ageColor(modified: Int64(now), now: now)).frame(width: 6, height: 6)
                        Text("Recent")
                        LinearGradient(colors: [EbbTheme.ageColor(modified: Int64(now), now: now), EbbTheme.ageColor(modified: Int64(now - 731 * 86_400), now: now)], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 65, height: 4).clipShape(Capsule())
                        Text("2+ years")
                    }
                }
            }.fixedSize()
            if let parent {
                let name = DiskFormat.locationName(parent)
                Button { open(parent) } label: { Label("Parent", systemImage: "arrow.up").fixedSize() }
                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                    .accessibilityLabel("Open parent folder " + name).help("Open " + parent)
            }
        }.frame(height: 36).font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
    }
}
