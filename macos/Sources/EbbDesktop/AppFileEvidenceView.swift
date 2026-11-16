import SwiftUI

struct AppFileEvidenceView: View {
    let node: AppFileNode
    var isCurrent = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: node.keptReason == nil ? node.symbol : "lock")
                    .font(.system(size: 22)).foregroundStyle(node.keptReason == nil ? EbbTheme.tide : EbbTheme.secondary)
                VStack(alignment: .leading, spacing: 5) {
                    Text(node.title).font(.system(size: 16, weight: .semibold)).lineLimit(2).truncationMode(.middle)
                    Text(node.keptReason != nil ? "Kept on your Mac" : isCurrent ? "Listed for review" : "Read-only results")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(EbbTheme.secondary)
                }
            }
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let reason = node.keptReason {
                        Text(reason).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(node.evidence.title).font(.system(size: 14, weight: .semibold))
                        Text(node.evidence.explanation).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let identifier = node.evidence.identifier {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Recorded identifier").font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.secondary)
                                .help(node.evidence.target.map { "Identity metadata: " + $0 } ?? "Container metadata")
                                .accessibilityHint(node.evidence.target.map { "Identity metadata: " + $0 } ?? "Container metadata")
                            Text(identifier).font(.system(size: 13)).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
                                .fixedSize(horizontal: false, vertical: true).help(identifier)
                        }
                    }
                    if let target = node.evidence.target, node.evidence.identifier == nil {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(node.evidence.targetTitle).font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.secondary)
                            Text(target).font(.system(size: 13)).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
                                .fixedSize(horizontal: false, vertical: true).help(target)
                        }
                    }
                    if let path = node.path {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Location").font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.secondary)
                            Text(path).font(.system(size: 13)).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
                                .fixedSize(horizontal: false, vertical: true).help(path)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 12)
            }.frame(maxHeight: 260)
            HStack {
                Text(node.evidence.source)
                Spacer()
                Text(node.bytes.map(DiskFormat.bytes) ?? "Size not measured").monospacedDigit()
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
        }.padding(20).frame(width: 400).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
    }
}
