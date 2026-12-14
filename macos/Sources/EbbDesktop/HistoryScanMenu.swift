import AppKit
import SwiftUI

/// Keep scan IDs separate from the localized titles, which can repeat within a second.
struct HistoryScanMenu: NSViewRepresentable {
    let title: String
    let choices: [HistoryScanDates.Entry]
    @Binding var selection: String

    func makeCoordinator() -> Coordinator { Coordinator(selection: $selection) }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        // SwiftUI supplies the width. Lay out only the displayed title, not every date in the menu.
        (button.cell as? NSPopUpButtonCell)?.usesItemFromMenu = false
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.target = context.coordinator
        button.action = #selector(Coordinator.pick(_:))
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        button.setAccessibilityLabel(title)
        context.coordinator.selection = $selection
        context.coordinator.update(button, choices: choices)
    }

    @MainActor
    final class Coordinator: NSObject {
        var selection: Binding<String>
        private var choices: [HistoryScanDates.Entry] = []

        init(selection: Binding<String>) { self.selection = selection }

        func update(_ button: NSPopUpButton, choices: [HistoryScanDates.Entry]) {
            if !self.choices.elementsEqual(choices, by: { $0.id == $1.id && $0.label == $1.label }) {
                let menu = NSMenu()
                for entry in choices {
                    let item = NSMenuItem(title: entry.label, action: nil, keyEquivalent: "")
                    item.representedObject = entry.id
                    menu.addItem(item)
                }
                button.menu = menu
                self.choices = choices
            }
            let selected = selection.wrappedValue
            let index = choices.firstIndex { $0.id == selected } ?? -1
            if index != button.indexOfSelectedItem { button.selectItem(at: index) }
            if let cell = button.cell as? NSPopUpButtonCell, cell.menuItem !== button.selectedItem {
                cell.menuItem = button.selectedItem
            }
        }

        @objc func pick(_ sender: NSPopUpButton) {
            guard let id = sender.selectedItem?.representedObject as? String, choices.contains(where: { $0.id == id }) else { return }
            selection.wrappedValue = id
        }
    }
}
