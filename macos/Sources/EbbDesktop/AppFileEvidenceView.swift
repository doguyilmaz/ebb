import AppKit
import SwiftUI

struct AppFileEvidenceView: View {
    let node: AppFileNode
    var isCurrent = true
    var embedded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: node.keptReason == nil ? node.symbol : "lock")
                    .font(.system(size: 22)).foregroundStyle(node.keptReason == nil ? EbbTheme.tide : EbbTheme.secondary)
                VStack(alignment: .leading, spacing: 5) {
                    Text(node.title).font(.system(size: 16, weight: .semibold)).lineLimit(2).truncationMode(.middle).help(node.title)
                    Text(node.keptReason != nil ? "Kept on your Mac" : isCurrent ? "Listed for review" : "Read-only results")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(EbbTheme.secondary)
                }
            }
            if let path = node.path { location(path) }
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let reason = node.keptReason { AppFileKeptReason(text: reason) }
                    if let effect = node.evidence.effect {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("If removed").font(.system(size: 13, weight: .semibold))
                            Text(effect).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if node.keptReason == nil, let note = node.evidence.selectionNote {
                        Text(note).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(node.evidence.title).font(.system(size: 14, weight: .semibold))
                        Text(node.evidence.explanation).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let label = node.evidence.serviceLabel {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Service label").font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.secondary)
                            Text(label).font(.system(size: 13)).textSelection(.enabled).lineLimit(2).truncationMode(.middle).help(label)
                        }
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
                    if let path = node.evidence.conflictingConfiguration {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Other plist with this label").font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.secondary)
                            Text(path).font(.system(size: 13)).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
                                .fixedSize(horizontal: false, vertical: true).help(path)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 12)
            }.id(node.path).frame(maxHeight: embedded ? .infinity : 230)
            HStack {
                Text(node.evidence.source)
                Spacer()
                Text(node.bytes.map(DiskFormat.bytes) ?? "Size not measured").monospacedDigit()
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
        }.padding(20).frame(width: embedded ? nil : 400)
            .frame(maxWidth: embedded ? .infinity : nil, maxHeight: embedded ? .infinity : nil, alignment: .topLeading)
            .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
            .modifier(PopoverInitialFocusReset(enabled: !embedded))
    }

    private func location(_ path: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Location").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button { copyLocation(to: .general) } label: {
                    Text("Copy location").foregroundStyle(EbbTheme.tide)
                }.buttonStyle(.borderless).help("Copy the full recorded path")
            }.font(.system(size: 12))
            Text(path).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).textSelection(.enabled)
                .lineLimit(2).truncationMode(.middle).fixedSize(horizontal: false, vertical: true).help(path)
        }
    }

    func copyLocation(to pasteboard: NSPasteboard) {
        guard let path = node.path else { return }
        pasteboard.clearContents()
        pasteboard.setString(path, forType: .string)
    }
}

private struct AppFileKeptReason: View {
    let text: String
    @State private var expanded = false
    @State private var truncated = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Why it stays").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if truncated || expanded {
                    Button { expanded.toggle() } label: {
                        Text(expanded ? "Show less" : "Read full reason").foregroundStyle(EbbTheme.tide)
                    }.buttonStyle(.borderless)
                }
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.tide)
            BoundedText(text: text, font: .system(size: 14), maxLines: 3, expanded: expanded, truncated: $truncated)
        }
    }
}
