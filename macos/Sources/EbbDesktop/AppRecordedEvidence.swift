import AppKit
import EbbCore
import SwiftUI

struct AppMatchingApplicationEvidence: View {
    let match: ApplicationRelatedMatch

    private var relationship: String {
        switch match.kind {
        case "same-identifier": "Same bundle identifier"
        case "location-rule": "Also matches this location"
        case "documented-overlap": "Known app location overlaps"
        case "program-location": "Contains the configured program"
        default: "Also associated with this location"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("Matching app").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button("Copy app path") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(match.path, forType: .string)
                }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
            }
            Text(match.name).font(EbbTheme.body.weight(.medium)).lineLimit(2).truncationMode(.middle).help(match.name)
            Text(relationship + " · " + match.bundleId).lineLimit(2).truncationMode(.middle)
                .accessibilityLabel(relationship + ", " + match.bundleId).help(match.bundleId)
            Text(match.path).textSelection(.enabled).lineLimit(2).truncationMode(.middle).help(match.path)
        }.font(EbbTheme.caption)
    }
}

struct AppRecordedEvidenceValue: View {
    let title: String
    let value: String
    let copyTitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(title).fontWeight(.medium).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(1).truncationMode(.middle).help(title)
                Spacer(minLength: 4)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(value, forType: .string)
                } label: {
                    Image(systemName: "document.on.document").frame(width: 22, height: 20).contentShape(Rectangle())
                }
                .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                .accessibilityLabel(copyTitle).help(copyTitle)
            }
            Text(value).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
                .fixedSize(horizontal: false, vertical: true).help(value)
        }.font(EbbTheme.caption)
    }
}

struct AppRecordedServiceEvidence: View {
    let service: ApplicationLaunchAgentReference

    private var title: String {
        switch service.scope {
        case "system": "System LaunchDaemon"
        case "shared": "LaunchAgent for all users"
        default: "LaunchAgent configuration"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(EbbTheme.caption.weight(.semibold)).accessibilityAddTraits(.isHeader)
            if let label = service.label, !label.isEmpty {
                AppRecordedEvidenceValue(title: "Service label", value: label, copyTitle: "Copy service label")
            }
            if let target = service.target, !target.isEmpty {
                AppRecordedEvidenceValue(title: service.targetKind == "bundle-relative" ? "App-relative program" : "Configured program",
                                         value: target, copyTitle: "Copy program path")
            }
            if let path = service.conflictPath, !path.isEmpty {
                AppRecordedEvidenceValue(title: "Other plist with this label", value: path, copyTitle: "Copy other plist path")
            }
        }
    }
}
