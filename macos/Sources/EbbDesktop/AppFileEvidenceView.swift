import AppKit
import EbbCore
import SwiftUI

struct AppFileEvidenceView: View {
    let node: AppFileNode
    var isCurrent = true
    var embedded = false
    var showsCopyAction = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: node.keptReason == nil ? node.symbol : "lock")
                    .font(.system(size: 22)).foregroundStyle(node.keptReason == nil ? EbbTheme.tide : EbbTheme.secondary)
                VStack(alignment: .leading, spacing: 5) {
                    Text(node.title).font(EbbTheme.heading).lineLimit(2).truncationMode(.middle).help(node.title)
                        .accessibilityAddTraits(.isHeader)
                    Text(node.keptReason != nil ? "Kept on your Mac" : isCurrent ? "Available for review" : "Read-only results")
                        .font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.secondary)
                }
            }
            if let path = node.path { location(path) }
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let reason = node.keptReason { AppFileKeptReason(text: reason) }
                    if let match = node.evidence.otherApplication { matchingApplication(match) }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(node.evidence.title).font(EbbTheme.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        Text(node.evidence.explanation).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let effect = node.evidence.effect {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("If removed").font(EbbTheme.caption.weight(.semibold)).accessibilityAddTraits(.isHeader)
                            Text(effect).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if node.keptReason == nil, let note = node.evidence.selectionNote {
                        Text(note).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let label = node.evidence.serviceLabel {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Service label").font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.secondary)
                            Text(label).font(EbbTheme.caption).textSelection(.enabled).lineLimit(2).truncationMode(.middle).help(label)
                        }
                    }
                    if let identifier = node.evidence.identifier {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Recorded identifier").font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.secondary)
                                .help(node.evidence.target.map { "Identity metadata: " + $0 } ?? "Container metadata")
                                .accessibilityHint(node.evidence.target.map { "Identity metadata: " + $0 } ?? "Container metadata")
                            Text(identifier).font(EbbTheme.caption).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
                                .fixedSize(horizontal: false, vertical: true).help(identifier)
                        }
                    }
                    if let target = node.evidence.target, node.evidence.identifier == nil {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(node.evidence.targetTitle).font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.secondary)
                            Text(target).font(EbbTheme.caption).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
                                .fixedSize(horizontal: false, vertical: true).help(target)
                        }
                    }
                    if let path = node.evidence.conflictingConfiguration {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Other plist with this label").font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.secondary)
                            Text(path).font(EbbTheme.caption).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
                                .fixedSize(horizontal: false, vertical: true).help(path)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 12)
            }.id(node.path).frame(maxHeight: embedded ? .infinity : 230)
            HStack {
                Text(node.evidence.source)
                Spacer()
                Text(node.bytes.map(DiskFormat.bytes) ?? "Size not measured").monospacedDigit()
            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
        }.padding(20).frame(width: embedded ? nil : 400)
            .frame(maxWidth: embedded ? .infinity : nil, maxHeight: embedded ? .infinity : nil, alignment: .topLeading)
            .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
    }

    private func location(_ path: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Location").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if showsCopyAction {
                    Button { copyLocation(to: .general) } label: {
                        Text("Copy location").foregroundStyle(EbbTheme.tide)
                    }.buttonStyle(.borderless).help("Copy the full recorded path")
                }
            }.font(EbbTheme.caption)
            Text(path).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).textSelection(.enabled)
                .lineLimit(2).truncationMode(.middle).fixedSize(horizontal: false, vertical: true).help(path)
        }
    }

    private func matchingApplication(_ match: ApplicationRelatedMatch) -> some View {
        let label: String
        switch match.kind {
        case "same-identifier": label = "Same bundle identifier"
        case "location-rule": label = "Also matches this location"
        case "documented-overlap": label = "Known app location overlaps"
        case "program-location": label = "Contains the configured program"
        default: label = "Also associated with this location"
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("Matching app").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if showsCopyAction {
                    Button("Copy app path") { copyPath(match.path, to: .general) }
                        .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                }
            }.font(EbbTheme.caption)
            Text(match.name).font(EbbTheme.body.weight(.medium)).lineLimit(2).truncationMode(.middle).help(match.name)
            Text(label + " · " + match.bundleId).lineLimit(2).truncationMode(.middle)
                .accessibilityLabel(label + ", " + match.bundleId).help(match.bundleId)
            Text(match.path).textSelection(.enabled).lineLimit(2).truncationMode(.middle).help(match.path)
        }.font(EbbTheme.caption)
    }

    func copyLocation(to pasteboard: NSPasteboard) {
        guard let path = node.path else { return }
        copyPath(path, to: pasteboard)
    }

    private func copyPath(_ path: String, to pasteboard: NSPasteboard) {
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
            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.tide)
            BoundedText(text: text, font: EbbTheme.body, maxLines: 3, expanded: expanded, truncated: $truncated)
        }
    }
}
