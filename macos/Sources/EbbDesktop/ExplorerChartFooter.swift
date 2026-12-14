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
    @FocusState private var parentFocused: Bool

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
                        Text("Recent")
                        HStack(spacing: 2) {
                            ForEach(EbbTheme.ageSwatches.indices, id: \.self) { index in
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(Color(nsColor: EbbTheme.ageSwatches[index])).frame(width: 10, height: 7)
                            }
                        }
                        .help("Last changed at scan time · under 7, 30, 91, 365 or 730 days, then 2+ years")
                        Text("2+ years")
                    }
                }
            }.fixedSize()
            parentControl.frame(width: 136, height: 36, alignment: .leading)
        }.frame(height: 36).font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
    }

    @ViewBuilder private var parentControl: some View {
        if let parent {
            let name = DiskFormat.locationName(parent)
            Button { open(parent) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.up").font(.system(size: 12, weight: .semibold))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Up to").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        Text(name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                }.padding(.horizontal, 8).frame(height: 34)
            }
            .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 7, focused: parentFocused))
            .foregroundStyle(EbbTheme.tide)
            .focused($parentFocused).modifier(QuietFocusStyle())
            .accessibilityLabel("Open parent folder " + name).help(parent)
        } else if root != nil {
            Text("Scan root").padding(.horizontal, 8).help(path)
        }
    }
}
