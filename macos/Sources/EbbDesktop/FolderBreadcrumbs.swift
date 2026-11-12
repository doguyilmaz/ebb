import Foundation
import SwiftUI

struct FolderBreadcrumbs: View {
    let path: String
    let root: String
    let open: (String) -> Void
    private var descendants: [String] {
        let prefix = root == "/" ? "/" : root + "/"
        guard path != root, path.hasPrefix(prefix) else { return [] }
        return path.dropFirst(prefix.count).split(separator: "/").map(String.init)
    }

    var body: some View {
        HStack(spacing: 7) {
            Button { open(root) } label: { Image(systemName: "internaldrive"); Text(root == "/" ? "This Mac" : URL(fileURLWithPath: root).lastPathComponent) }
                .buttonStyle(.borderless).foregroundStyle(EbbTheme.muted)
            if descendants.count > 3 { Image(systemName: "ellipsis").foregroundStyle(EbbTheme.muted) }
            ForEach(Array(descendants.enumerated().suffix(3)), id: \.offset) { index, name in
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(EbbTheme.control)
                Button(name) { open(URL(fileURLWithPath: root).appendingPathComponent(descendants.prefix(index + 1).joined(separator: "/")).path) }
                    .buttonStyle(.borderless).foregroundStyle(index == descendants.count - 1 ? EbbTheme.ink : EbbTheme.muted)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }.font(.system(size: 13)).help(path)
    }
}
