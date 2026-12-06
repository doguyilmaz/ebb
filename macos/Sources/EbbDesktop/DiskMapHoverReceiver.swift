@MainActor
protocol DiskMapHoverReceiver: AnyObject {
    func receiveHover(_ focus: DiskMapHoverFocus?)
}
