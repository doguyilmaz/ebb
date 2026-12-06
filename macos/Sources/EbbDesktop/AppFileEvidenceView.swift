import AppKit
import EbbCore
import SwiftUI

struct AppFileEvidenceView: View {
    let node: AppFileNode
    var isCurrent = true
    var embedded = false
    var showsLocationCopyAction = true
    var selection: Bool? = nil

    private var status: String {
        if node.keptReason != nil { return "Kept on your Mac" }
        if !isCurrent { return "Read-only results" }
        if let selection { return selection ? "Selected for review" : "Not selected for review" }
        return "Available for review"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: node.keptReason == nil ? node.symbol : "lock")
                    .font(.system(size: 22)).foregroundStyle(node.keptReason == nil ? EbbTheme.tide : EbbTheme.secondary)
                VStack(alignment: .leading, spacing: 5) {
                    Text(node.title).font(EbbTheme.heading).lineLimit(2).truncationMode(.middle).help(node.title)
                        .accessibilityAddTraits(.isHeader)
                    Text(status)
                        .font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.secondary)
                }
            }
            if let path = node.path { location(path) }
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let reason = node.keptReason { AppFileKeptReason(text: reason) }
                    if node.keptReason == nil { removalEffect }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(node.evidence.title).font(EbbTheme.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        Text(node.evidence.explanation).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if node.keptReason != nil { removalEffect }
                    if node.keptReason == nil, let note = node.evidence.selectionNote {
                        Text(note).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let match = node.evidence.otherApplication { AppMatchingApplicationEvidence(match: match) }
                    if let label = node.evidence.serviceLabel {
                        AppRecordedEvidenceValue(title: "Service label", value: label, copyTitle: "Copy service label")
                    }
                    if let identifier = node.evidence.identifier {
                        AppRecordedEvidenceValue(title: "Recorded identifier", value: identifier, copyTitle: "Copy recorded identifier")
                    }
                    if let target = node.evidence.target {
                        AppRecordedEvidenceValue(title: node.evidence.targetTitle, value: target,
                                                 copyTitle: node.evidence.identifier == nil ? "Copy program path" : "Copy metadata path")
                    }
                    if let path = node.evidence.conflictingConfiguration {
                        AppRecordedEvidenceValue(title: "Other plist with this label", value: path, copyTitle: "Copy other plist path")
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

    @ViewBuilder private var removalEffect: some View {
        if let effect = node.evidence.effect {
            VStack(alignment: .leading, spacing: 6) {
                Text("If removed").font(EbbTheme.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text(effect).font(EbbTheme.body).foregroundStyle(EbbTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func location(_ path: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Location").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if showsLocationCopyAction {
                    Button { copyLocation(to: .general) } label: {
                        Text("Copy location").foregroundStyle(EbbTheme.tide)
                    }.buttonStyle(.borderless).help("Copy the full recorded path")
                }
            }.font(EbbTheme.caption)
            Text(path).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).textSelection(.enabled)
                .lineLimit(2).truncationMode(.middle).fixedSize(horizontal: false, vertical: true).help(path)
        }
    }

    func copyLocation(to pasteboard: NSPasteboard) {
        guard let path = node.path else { return }
        copy(path, to: pasteboard)
    }

    private func copy(_ value: String, to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.setString(value, forType: .string)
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
