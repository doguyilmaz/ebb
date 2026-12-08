import EbbCore
import Foundation

/// Native visual feedback only. No ObservableObject, file operation or selection
/// authority; receiver references are weak and all admission lives on MainActor.
@MainActor
final class DiskMapHoverState {
    private var context: DiskMapHoverContext?
    private var registrations: [UUID: DiskMapHoverRegistration] = [:]
    private var focused: DiskMapHoverFocus?
    private var keyboardFocus: DiskMapHoverFocus?
    private(set) var publications = 0
    var current: DiskMapHoverFocus? {
        if let focused, valid(focused.lease) { return focused }
        if let keyboardFocus, valid(keyboardFocus.lease) { return keyboardFocus }
        return nil
    }
    func retainedReceiverCount() -> Int { prune(); return registrations.count }

    func configure(_ slice: DiskSlice?) {
        configure(root: slice?.root, base: slice?.path ?? "")
    }
    func configure(root: DiskNode?, base: String) {
        if root == nil, context == nil { return }
        if let root, context?.base.utf8.elementsEqual(base.utf8) == true, context?.root == root { return }
        let retired = Array(registrations.values)
        registrations.removeAll(); focused = nil; keyboardFocus = nil
        context = root.map { DiskMapHoverContext(root: $0, base: base) }
        for registration in retired { registration.receiver?.receiveHover(nil) }
    }
    func contextID(root: DiskNode, base: String) -> UUID? {
        guard context?.base.utf8.elementsEqual(base.utf8) == true, context?.root == root else { return nil }
        return context?.id
    }
    func register(owner: UUID, context id: UUID, source: DiskMapHoverSource, receiver: any DiskMapHoverReceiver) -> DiskMapHoverLease? {
        prune()
        guard context?.id == id else { return nil }
        context?.prepareForInteraction()
        let lease = DiskMapHoverLease(context: id, owner: owner, source: source)
        registrations[owner] = DiskMapHoverRegistration(lease: lease, receiver: receiver)
        receiver.receiveHover(current)
        return lease
    }
    func unregister(_ lease: DiskMapHoverLease) {
        guard registrations[lease.owner]?.lease == lease else { return }
        registrations.removeValue(forKey: lease.owner)
        let clearedPointer = focused?.lease == lease
        let clearedKeyboard = keyboardFocus?.lease == lease
        if clearedPointer { focused = nil }
        if clearedKeyboard { keyboardFocus = nil }
        if clearedPointer || (clearedKeyboard && focused == nil) { publish() }
    }
    func focus(_ item: DiskMapHoverItem, from lease: DiskMapHoverLease) {
        if valid(lease), focused?.lease == lease, focused?.item == item { return }
        prune()
        guard valid(lease) else { return }
        guard let node = context?.nodes?[item] else {
            if focused != nil { focused = nil; publish() }
            return
        }
        guard focused?.lease != lease || focused?.item != item else { return }
        focused = DiskMapHoverFocus(item: item, node: node, lease: lease); publish()
    }
    func clear(from lease: DiskMapHoverLease) {
        guard valid(lease), focused?.lease == lease else { return }
        focused = nil; publish()
    }

    func focusFromKeyboard(_ item: DiskMapHoverItem, from lease: DiskMapHoverLease) {
        guard valid(lease), lease.source == .row, let node = context?.nodes?[item],
              keyboardFocus?.lease != lease || keyboardFocus?.item != item else { return }
        keyboardFocus = DiskMapHoverFocus(item: item, node: node, lease: lease, fromKeyboard: true)
        focused = nil
        publish()
    }

    func clearKeyboardFocus(from lease: DiskMapHoverLease) {
        guard keyboardFocus?.lease == lease else { return }
        keyboardFocus = nil
        if focused == nil { publish() }
    }
    private func valid(_ lease: DiskMapHoverLease) -> Bool {
        context?.id == lease.context && registrations[lease.owner]?.lease == lease && registrations[lease.owner]?.receiver != nil
    }
    private func prune() {
        let expired = registrations.filter { $0.value.receiver == nil }.map(\.key)
        for owner in expired { registrations.removeValue(forKey: owner) }
        let previous = focused ?? keyboardFocus
        if let focused, !valid(focused.lease) { self.focused = nil }
        if let keyboardFocus, !valid(keyboardFocus.lease) { self.keyboardFocus = nil }
        let remaining = focused ?? keyboardFocus
        if previous?.lease != remaining?.lease || previous?.fromKeyboard != remaining?.fromKeyboard { publish() }
    }
    private func publish() {
        publications += 1
        // A receiver may retire its context while being notified. Recheck each
        // lease and read the current focus rather than replaying an old value.
        for registration in Array(registrations.values) where valid(registration.lease) {
            registration.receiver?.receiveHover(current)
        }
    }
}
