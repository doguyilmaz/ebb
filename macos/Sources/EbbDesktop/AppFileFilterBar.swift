import AppKit
import SwiftUI

struct AppFileFilterBar: View {
    @Binding var filter: AppFileFilter
    @Binding var selection: Set<String>
    let inventory: AppFileInventory?
    let canSelect: Bool
    @State private var showsSelection = false
    @StateObject private var selectionInput = WindowKeyboardInput.State()

    private var canChoose: Bool { canSelect && inventory?.removablePaths.isEmpty == false }

    var body: some View {
        HStack(spacing: 12) {
            EbbSearchField(prompt: "Find a file or location", text: $filter.query)
                .frame(minWidth: 160, maxWidth: .infinity)
            Picker("Show app files", selection: $filter.scope) {
                ForEach(AppFileScope.allCases) { Text($0.rawValue).tag($0) }
            }.labelsHidden().pickerStyle(.segmented).frame(width: 208)
            Button {
                guard canChoose else { return }
                selectionInput.usesKeyboard = NSApp.currentEvent?.type == .keyDown || NSApp.currentEvent?.type == .keyUp
                showsSelection.toggle()
            } label: {
                Label("Select…", systemImage: "checklist")
            }.buttonStyle(EbbButtonStyle()).fixedSize().disabled(!canChoose)
                .help("Choose files to check together before reviewing.")
                .accessibilityIdentifier("apps.selection.open")
                .popover(isPresented: $showsSelection, arrowEdge: .bottom) {
                    if canChoose, let inventory {
                        AppSelectionPanel(inventory: inventory, selection: selection, input: selectionInput) { preset in
                            guard showsSelection, canChoose else { return }
                            selection = preset?.paths(in: inventory) ?? []
                            showsSelection = false
                        }
                    }
                }
        }.padding(.horizontal, AppWorkspaceMetrics.inset)
            .frame(height: AppWorkspaceMetrics.fileControlsHeight)
            .onChange(of: canChoose) { if !$0 { showsSelection = false } }
    }
}
