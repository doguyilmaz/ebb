import SwiftUI

struct PackageVersionsView: View {
    let entry: PackageEntry
    var body: some View {
        WorkspaceScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(entry.name).font(.system(size: 17, weight: .semibold)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Text("\(entry.versions.count.formatted()) recorded \(entry.versions.count == 1 ? "version" : "versions")").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                ForEach(Array(entry.versions.enumerated()), id: \.offset) { _, version in
                    Text(version).font(.system(size: 14, design: .monospaced)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
                if entry.versions.isEmpty { Text("The scan did not report a version for this package.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary) }
            }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(width: 390, height: 340).background(EbbTheme.panel)
            .modifier(PopoverInitialFocusReset())
    }
}
