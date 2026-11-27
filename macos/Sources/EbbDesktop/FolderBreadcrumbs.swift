import Foundation
import SwiftUI

struct FolderBreadcrumbs: View {
    let path: String
    let root: String
    let open: (String) -> Void
    var body: some View {
        let trail = FolderBreadcrumb.trail(path: path, root: root)
        let descendants = Array(trail.dropFirst())
        HStack(spacing: 7) {
            if let first = trail.first { crumb(first, current: descendants.isEmpty).layoutPriority(1) }
            if descendants.count > 3 {
                Menu {
                    ForEach(descendants.dropLast(3)) { item in
                        Button { open(item.path) } label: { Label(item.name, systemImage: "folder") }
                            .help(item.path).accessibilityLabel("Open " + item.path)
                    }
                } label: { Image(systemName: "ellipsis").frame(width: 24, height: 20) }
                    .menuStyle(.borderlessButton).fixedSize()
                    .accessibilityLabel("Earlier folders").help("Open an earlier folder in this path")
            }
            ForEach(descendants.suffix(3)) { item in
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(EbbTheme.control).fixedSize()
                crumb(item, current: item == trail.last).layoutPriority(item == trail.last ? 1 : 0)
            }
            Spacer(minLength: 0)
        }.font(.system(size: 13)).help(path)
    }

    @ViewBuilder private func crumb(_ item: FolderBreadcrumb, current: Bool) -> some View {
        let label = Text(item.name).lineLimit(1).truncationMode(.middle)
            .fixedSize(horizontal: false, vertical: true)
        if current {
            label.font(.system(size: 13, weight: .medium)).foregroundStyle(EbbTheme.ink)
                .help(item.path).accessibilityLabel("Current folder " + item.path)
        } else {
            Button { open(item.path) } label: { label }
                .buttonStyle(.borderless).foregroundStyle(EbbTheme.muted)
                .help(item.path).accessibilityLabel("Open " + item.path)
        }
    }
}
