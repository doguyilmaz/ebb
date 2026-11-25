import SwiftUI

struct StorageDiscoveryDetails: View {
    let phase: StoragePickerPhase

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Location details").font(EbbTheme.heading)
            if case .ready(let catalog, _) = phase {
                WorkspaceScrollView {
                    VStack(spacing: 0) {
                        ForEach(catalog.issues.indices, id: \.self) { index in
                            let issue = catalog.issues[index]
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: symbol(for: issue.reason))
                                    .foregroundStyle(EbbTheme.warning).frame(width: 18)
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(title(for: issue.reason)).font(.system(size: 13, weight: .medium))
                                    Text(issue.path).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                                        .lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                                        .help(issue.path).frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                                .frame(height: 76, alignment: .center)
                            if index != catalog.issues.indices.last || catalog.truncated { Divider() }
                        }
                        if catalog.truncated {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("More locations may be available").font(.system(size: 13, weight: .medium))
                                Text("Discovery reached its limit. Use Choose folder for another location.")
                                    .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 76)
                        }
                    }.padding(.trailing, 6)
                }.frame(maxHeight: min(308, CGFloat(catalog.issues.count + (catalog.truncated ? 1 : 0)) * 77))
                if !catalog.issues.isEmpty {
                    Text(recoveryHint(for: catalog.issues.map(\.reason)))
                        .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if case .failed(let message) = phase {
                errorDetail(message)
            } else if case .retained(_, let message) = phase {
                errorDetail(message)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
    }

    private func errorDetail(_ message: String) -> some View {
        WorkspaceScrollView {
            Text(message).font(.system(size: 13)).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 6)
        }.frame(maxHeight: .infinity)
    }

    private func title(for reason: String) -> String {
        switch reason {
        case "alias-not-followed": "Shortcut not followed"
        case "permission-required": "Access needed"
        case "invalid-entry": "Location name couldn’t be read"
        default: "Metadata unavailable"
        }
    }

    private func symbol(for reason: String) -> String {
        switch reason {
        case "alias-not-followed": "arrow.turn.up.right"
        case "permission-required": "lock"
        default: "exclamationmark.circle"
        }
    }

    private func recoveryHint(for reasons: [String]) -> String {
        if reasons.allSatisfy({ $0 == "alias-not-followed" }) {
            return "Choose the original folder directly. Discovery doesn’t follow shortcuts."
        }
        if reasons.contains("alias-not-followed") {
            return "For a shortcut, choose the original folder directly. For access issues, check Finder and refresh."
        }
        return "Check the location in Finder, then refresh. You can also choose a folder directly."
    }
}
