@MainActor
final class DiskMapHoverRegistration {
    let lease: DiskMapHoverLease
    weak var receiver: (any DiskMapHoverReceiver)?
    init(lease: DiskMapHoverLease, receiver: any DiskMapHoverReceiver) { self.lease = lease; self.receiver = receiver }
}
