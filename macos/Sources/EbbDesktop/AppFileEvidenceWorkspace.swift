import SwiftUI

struct AppFileEvidenceWorkspace<Files: View>: View {
    private enum HeaderAction { case back, selection, copy }

    let inventory: AppFileInventory?
    let isCurrent: Bool
    var draft: AppFileEvidenceDraft? = nil
    var helpers: AppBackgroundHelperScope?
    @ViewBuilder let files: (_ covered: Bool, _ inspect: @escaping (AppFileEvidenceRoute) -> Void, _ openHelpers: @escaping () -> Void) -> Files
    @State private var route: AppFileEvidenceRoute?
    @State private var helpersPath: String?
    @FocusState private var focusedAction: HeaderAction?

    private var active: AppFileEvidenceRoute? {
        guard let route, inventory?.contains(route.node) == true else { return nil }
        return route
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
                if !showing { route = nil }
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
                    details.restoreListFocus()
                    route = nil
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
            evidence
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(EbbTheme.paper)
        .onAppear { if details.fromKeyboard { focusedAction = .back } }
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
            }
    }
}

struct AppFileEvidenceDraft {
    let selected: Set<String>
    let change: (AppFileNode, Bool) -> Void
}
