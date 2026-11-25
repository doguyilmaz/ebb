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

    @MainActor func canCheckChanges(in store: EbbStore) -> Bool {
        client != nil && scan != nil && !store.working
    }

    @MainActor func checkChanges(in store: EbbStore) async {
        guard !Task.isCancelled, !store.working else { return }
        guard owns(store) else {
            store.error = "The last scan changed. Open quick actions or search again to check its current location."
            return
        }
        guard client != nil, let scan else { return }
        await store.scan(root: scan.root, full: false, expectedRootIdentity: scan.rootIdentity)
    }
}
