import EbbCore

struct SavedScanSource: Equatable {
    let client: EbbClient?
    let scan: Meta?

    @MainActor init(store: EbbStore) {
        client = store.client
        scan = store.status?.last
    }

    init(client: EbbClient?, scan: Meta?) {
        self.client = client
        self.scan = scan
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.client === rhs.client && lhs.scan == rhs.scan
    }

    @MainActor func owns(_ store: EbbStore) -> Bool { self == Self(store: store) }

    @MainActor static func scanActionAvailable(in store: EbbStore) -> Bool {
        !store.working && !store.liveScan.command.isPending && !store.liveScan.checkingSavedLocation
    }

    @MainActor func canCheckChanges(in store: EbbStore) -> Bool {
        client != nil && scan != nil && Self.scanActionAvailable(in: store)
    }

    @MainActor func checkChanges(in store: EbbStore) async {
        guard !Task.isCancelled, Self.scanActionAvailable(in: store) else { return }
        guard owns(store) else {
            store.error = "The last scan changed. Open quick actions or search again to check its current location."
            return
        }
        guard client != nil, scan != nil else { return }
        await store.scanSavedLocation(full: false)
    }
}
