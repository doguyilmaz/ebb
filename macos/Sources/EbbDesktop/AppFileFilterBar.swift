import AppKit
import SwiftUI

struct AppFileFilterBar: View {
    @Binding var filter: AppFileFilter
    let selection: Set<String>
    let inventory: AppFileInventory?
    let canSelect: Bool
    let choose: (AppSelectionPreset?) -> Void

    var body: some View {
        HStack(spacing: 12) {
            EbbSegmentedControl(label: "Show app files", selection: $filter.scope, options: AppFileScope.allCases) {
                $0 == .all ? "All files" : $0.rawValue
            }.frame(width: 240)
            EbbSearchField(prompt: "Find files", text: $filter.query)
                .frame(minWidth: 120, maxWidth: .infinity)
                .help("Find a file by name, folder or location")
            AppSelectionButton(inventory: inventory, selection: selection, canSelect: canSelect, choose: choose)
        }.padding(.horizontal, AppWorkspaceMetrics.inset)
            .frame(height: AppWorkspaceMetrics.fileControlsHeight)
    }
}

struct AppSelectionButton: View {
    let inventory: AppFileInventory?
    let selection: Set<String>
    let canSelect: Bool
    let choose: (AppSelectionPreset?) -> Void
    @State private var showsSelection = false
    @StateObject private var selectionInput = WindowKeyboardInput.State()

    private var canChoose: Bool { canSelect && inventory?.removablePaths.isEmpty == false }

    var body: some View {
        selectionTrigger
            .onChange(of: showsSelection) { if !$0 { selectionInput.forwardingWindow = nil } }
            .popover(isPresented: $showsSelection, arrowEdge: .leading) {
                if canChoose, let inventory {
                    AppSelectionPanel(inventory: inventory, selection: selection, input: selectionInput,
                                      cancel: { showsSelection = false }) { preset in
                        guard showsSelection, canChoose else { return }
                        choose(preset)
                        showsSelection = false
                    }
                    .onExitCommand { showsSelection = false }
                }
            }
            .onChange(of: canChoose) { if !$0 { showsSelection = false } }
            .onChange(of: inventory.map(ObjectIdentifier.init)) { _ in showsSelection = false }
    }

    @ViewBuilder private var selectionTrigger: some View {
        if showsSelection { selectionButton.keyboardShortcut(.cancelAction) }
        else { selectionButton }
    }

    private var selectionButton: some View {
        Button {
            guard canChoose else { return }
            selectionInput.forwardingWindow = NSApp.keyWindow
            selectionInput.usesKeyboard = NSApp.currentEvent?.type == .keyDown || NSApp.currentEvent?.type == .keyUp
            showsSelection.toggle()
        } label: {
            Label("Choose files…", systemImage: "checklist")
        }.buttonStyle(EbbButtonStyle()).fixedSize().disabled(!canChoose)
            .help("Preview which files will be checked for review.")
            .accessibilityIdentifier("apps.selection.open")
    }
}
