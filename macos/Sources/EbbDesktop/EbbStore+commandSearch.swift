extension EbbStore {
    func choosePaletteCommand(_ destination: PaletteDestination) {
        guard showCommands else { return }
        pendingPaletteDestination = destination
        showCommands = false
    }

    @discardableResult func finishPaletteDismissal() -> Bool {
        guard let destination = pendingPaletteDestination else { return false }
        pendingPaletteDestination = nil
        showCommands = false
        destination.perform(in: self)
        return true
    }
}
