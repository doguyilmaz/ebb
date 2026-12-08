import EbbRuntime
import SwiftUI

struct BrewReviewView: View {
    let review: BrewReview
    let allowed: Bool
    var context: BrewReviewContext = .packages
    var running: [BrewRunningApplication] = []
    var checkingActivity = false
    var unavailableReason: String? = nil
    var quit: () -> Void = {}
    let run: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showNotes = false

    var body: some View {
        VStack(spacing: 0) {
            header
            WorkspaceDivider()
            if let package = review.package {
                WorkspaceScrollView {
                    evidence(package)
                }.frame(height: evidenceHeight)
            } else {
                Text("Refresh Homebrew, taps and package metadata from configured sources. Homebrew may also migrate renamed or moved packages.")
                    .font(EbbTheme.body).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(24)
            }
            WorkspaceDivider()
            footer
        }.frame(width: 550).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 11) {
            Label(title, systemImage: symbol).font(EbbTheme.title)
                .lineLimit(2).truncationMode(.middle).fixedSize(horizontal: false, vertical: true)
                .help(title).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 4) {
                Text("Homebrew installation").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                Text(review.executable).font(EbbTheme.mono).lineLimit(2).truncationMode(.middle)
                    .textSelection(.enabled).help(review.executable)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 17)
    }

    private func evidence(_ package: BrewPackage) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            versions(package)
            if review.action.operation == .upgrade {
                Text(package.kind == .cask ? "Homebrew will replace the installed package and may install dependencies or run installer and service steps. Save your work and keep the listed apps closed until it finishes. Automatic cleanup is disabled." : "Homebrew may also install or update dependencies and repair dependent packages. Package scripts can change settings or services. Automatic cleanup and autoremove are disabled.")
                    .font(EbbTheme.body).fixedSize(horizontal: false, vertical: true)
            } else {
                BrewManagementReviewDetails(action: review.action)
            }
            if !review.applications.isEmpty {
                WorkspaceDivider()
                BrewReviewApplications(applications: review.applications, running: running, checking: checkingActivity)
            }
            if let notes = package.cask?.notes, !notes.isEmpty {
                Button("Package notes…") { showNotes = true }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                    .popover(isPresented: $showNotes) { BrewPackageNotes(text: notes) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.vertical, 18)
    }

    private func versions(_ package: BrewPackage) -> some View {
        let versions = BrewVersionPresentation(package)
        return VStack(alignment: .leading, spacing: 10) {
            Text(package.token).font(EbbTheme.mono).foregroundStyle(EbbTheme.secondary)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            HStack(alignment: .top, spacing: 18) {
                version(BrewVersionPresentation.installedTitle, versions.installed)
                if review.action.operation == .upgrade {
                    version(BrewVersionPresentation.catalogTitle, versions.catalog)
                }
            }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(EbbTheme.line, lineWidth: 0.5).allowsHitTesting(false))
    }

    private func version(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            Text(value).font(EbbTheme.body.weight(.medium)).monospacedDigit()
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var evidenceHeight: CGFloat {
        if !review.applications.isEmpty { return 344 }
        switch review.action {
        case .remove(_, .blocked): return 314
        case .remove, .upgrade: return 222
        case .pin, .unpin, .refreshCatalog: return 178
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Text(decisionNote).font(EbbTheme.caption)
                    .foregroundStyle(hasDecisionBlock ? EbbTheme.warning : EbbTheme.secondary)
                    .lineLimit(2).help(decisionNote)
                Spacer(minLength: 0)
                if allowed && !checkingActivity && appsRunning {
                    Button("Quit apps", action: quit).font(EbbTheme.caption).fixedSize()
                }
            }.frame(height: 34, alignment: .leading)
            HStack {
                Button("Go back") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if review.action.operation == .remove {
                    Button("Remove package", role: .destructive, action: run).buttonStyle(.bordered).disabled(hasDecisionBlock)
                } else {
                    Button(confirmTitle, action: run).buttonStyle(EbbButtonStyle(tone: .primary))
                        .keyboardShortcut(.defaultAction).disabled(hasDecisionBlock)
                }
            }
        }.padding(.horizontal, 24).padding(.vertical, 12).background(EbbTheme.panel)
    }

    private var appsRunning: Bool {
        running.contains { current in review.applications.contains { $0.matches(current) } }
    }

    private var hasDecisionBlock: Bool {
        !allowed || checkingActivity || !review.action.canPerform || appsRunning
    }

    private var decisionNote: String {
        if !allowed { return unavailableReason ?? "This change is currently unavailable." }
        if checkingActivity { return "Checking running apps…" }
        if appsRunning { return "Close the running apps before continuing." }
        if case .remove(_, .blocked) = review.action { return "Installed dependents are keeping this package in place." }
        switch review.action {
        case .upgrade: return "Stopping won’t roll back changes. There’s no Undo in ebb."
        case .remove: return "Homebrew removal has no Undo in ebb."
        case .pin, .unpin: return "You can change this setting again from Manage."
        case .refreshCatalog: return "Completed changes can remain if you stop."
        }
    }

    private var title: String {
        guard let package = review.package else { return context.catalogTitle }
        switch review.action {
        case .pin: return "Keep \(package.name)’s version"
        case .unpin: return "Allow updates for \(package.name)"
        case .remove: return "Remove \(package.name)?"
        default: return "Update \(package.name)"
        }
    }

    private var symbol: String {
        switch review.action {
        case .refreshCatalog: "arrow.clockwise"
        case .pin: "pin"
        case .unpin: "pin.slash"
        case .remove: "trash"
        case .upgrade: "shippingbox"
        }
    }

    private var confirmTitle: String {
        switch review.action {
        case .refreshCatalog: context.catalogAction
        case .pin: "Keep this version"
        case .unpin: "Allow Homebrew updates"
        default: "Update package"
        }
    }
}
