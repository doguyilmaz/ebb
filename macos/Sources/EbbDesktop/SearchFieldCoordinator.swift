import AppKit
import SwiftUI

@MainActor
final class SearchFieldCoordinator: NSObject, NSSearchFieldDelegate {
    var text: Binding<String>
    weak var field: NSSearchField?
    private(set) var isDetached = false
    init(text: Binding<String>) { self.text = text }
    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSSearchField else { return }
        publish(field)
    }
    @objc func searchChanged(_ sender: NSSearchField) { publish(sender) }
    private func publish(_ sender: NSSearchField) {
        guard !isDetached, sender === field, sender.isEnabled, !text.wrappedValue.utf8.elementsEqual(sender.stringValue.utf8) else { return }
        text.wrappedValue = sender.stringValue
    }
    func detach() {
        isDetached = true; field?.delegate = nil; field?.target = nil; field?.action = nil
        field = nil; text = .constant("")
    }
}
