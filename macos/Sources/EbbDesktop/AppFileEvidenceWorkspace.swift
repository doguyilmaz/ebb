import EbbCore
import SwiftUI

struct AppFileEvidenceWorkspace<Files: View>: View {
    private enum HeaderAction { case back, selection, copy, check, changes }
    private struct Recheck {
        let application: ApplicationMetadata
        let location: ApplicationInspectionLocation?
    }

    let inventory: AppFileInventory?
    let isCurrent: Bool
    var draft: AppFileEvidenceDraft? = nil
    var helpers: AppBackgroundHelperScope?
    var check: AppFileEvidenceCheck? = nil
    @ViewBuilder let files: (_ covered: Bool, _ inspect: @escaping (AppFileEvidenceRoute) -> Void, _ openHelpers: @escaping () -> Void) -> Files
    @State private var route: AppFileEvidenceRoute?
    @State private var helpersPath: String?
    @State private var recheck: Recheck?
    @FocusState private var focusedAction: HeaderAction?

    private var active: AppFileEvidenceRoute? {
        guard let route, let inventory else { return nil }
        if inventory.contains(route.node) { return route }
        guard let recheck, let location = recheck.location,
              let checked = check?.file(matching: location, application: recheck.application),
              inventory.contains(checked) else { return nil }
        return AppFileEvidenceRoute(node: checked, fromKeyboard: route.fromKeyboard, restoreListFocus: route.restoreListFocus)
    }

    var body: some View {
        let details = active
        let showingHelpers = helpersPath != nil && helpersPath == helpers?.appPath
        let covered = details != nil || showingHelpers
        files(covered, { route = $0 }, showHelpers)
            .opacity(covered ? 0 : 1)
            .allowsHitTesting(!covered)
            .disabled(covered)
            .accessibilityHidden(covered)
            .overlay {
                if showingHelpers, let helpers {
                    AppBackgroundHelpersView(state: helpers.store.backgroundItemsState, appPath: helpers.appPath,
                        appName: helpers.appName, context: helpers.context, close: { helpersPath = nil }) { item in
                            guard helpers.open(item) else { return false }
                            helpersPath = nil
                            return true
                        }
                } else if let details { inspector(details) }
            }
            .onChange(of: covered) { showing in
                if !showing { route = nil; recheck = nil }
            }
            .onChange(of: helpers?.appPath) { _ in helpersPath = nil }
    }

    private func showHelpers() {
        guard let helpers else { return }
        route = nil
        if helpers.context.historicalIdentifier != nil { helpers.store.backgroundItemsState.requestRefresh() }
        helpersPath = helpers.appPath
    }

    private func inspector(_ details: AppFileEvidenceRoute) -> some View {
        let selection = isCurrent ? details.node.path.flatMap { path in
            details.node.removablePaths.contains(path) ? draft?.selected.contains(path) : nil
        } : nil
        let evidence = AppFileEvidenceView(node: details.node, isCurrent: isCurrent, embedded: true, showsLocationCopyAction: false,
                                           selection: selection)
        return VStack(spacing: 0) {
            HStack(spacing: 16) {
                headerAction("App files", symbol: "chevron.left", target: .back) {
                    details.restoreListFocus(details.node)
                    route = nil
                    recheck = nil
                }
                .accessibilityLabel("Back to app files").keyboardShortcut(.cancelAction)
                Text("File details").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let selection {
                    headerAction(selection ? "Remove from selection" : "Include in review",
                                 symbol: selection ? "minus.circle" : "plus.circle", target: .selection) {
                        changeDraft(for: details.node, included: !selection)
                    }
                    .help("Change the draft for this file.")
                    .accessibilityIdentifier("apps.file-evidence.change-selection")
                }
                headerAction("Copy location", symbol: "document.on.document", target: .copy) {
                    evidence.copyLocation(to: .general)
                }
                .keyboardShortcut("c", modifiers: [.option, .command])
                .help("Copy the full recorded path (⌥⌘C)")
            }.padding(.horizontal, 20).frame(height: 50)
            WorkspaceDivider()
            if let check {
                checkLine(check, path: details.node.path)
                WorkspaceDivider()
            }
            evidence
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(EbbTheme.paper)
        .onAppear { if details.fromKeyboard { focusedAction = .back } }
    }

    private func checkLine(_ check: AppFileEvidenceCheck, path: String?) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Image(systemName: "clock").opacity(check.isChecking ? 0 : 1)
                if check.isChecking { ProgressView().controlSize(.small) }
            }.frame(width: 16, height: 16).accessibilityHidden(true)
            Text(check.timestamp).lineLimit(1).help(check.timestamp)
            Spacer(minLength: 8)
            if let message = check.failureDetails { AppInspectionFailureDetails(message: message) }
            if check.isCurrent, let notice = check.result.selectionChangeNotice, let show = check.showChanges {
                headerAction(notice, symbol: "exclamationmark.circle", target: .changes, action: show)
                    .accessibilityIdentifier("apps.file-evidence.selection-changes")
            }
            if check.isChecking {
                Text("Checking files…").lineLimit(1)
                headerAction("Stop", symbol: "stop.circle", target: .check) { check.stop?() }
                    .disabled(check.stop == nil)
            } else {
                headerAction("Check again", symbol: "arrow.clockwise", target: .check) {
                    guard let refresh = check.refresh else { return }
                    let previous = recheck
                    recheck = .init(application: check.result.report.application, location: path.flatMap(check.location(at:)))
                    if !refresh() { recheck = previous }
                }
                .disabled(check.refresh == nil)
                .accessibilityIdentifier("apps.file-evidence.recheck")
            }
        }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            .padding(.horizontal, 20).frame(height: 36).background(EbbTheme.panel)
    }

    private func changeDraft(for node: AppFileNode, included: Bool) {
        guard isCurrent, active?.node === node else { return }
        draft?.change(node, included)
    }

    private func headerAction(_ title: String, symbol: String, target: HeaderAction, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: symbol) }
            .buttonStyle(.plain).font(EbbTheme.caption.weight(.semibold)).foregroundStyle(EbbTheme.tide)
            .focused($focusedAction, equals: target).modifier(QuietFocusStyle())
            .overlay {
                RoundedRectangle(cornerRadius: 4).stroke(EbbTheme.tide.opacity(focusedAction == target ? 1 : 0), lineWidth: 1).padding(-4)
                    .allowsHitTesting(false)
            }
    }
}

struct AppFileEvidenceDraft {
    let selected: Set<String>
    let change: (AppFileNode, Bool) -> Void
}
