/// Both icon stages use bounded storage. A hit moves one entry to the newest
/// end without searching the other icons on the scrolling thread.
final class AppIconCache<Image> {
    private final class Entry {
        let request: AppIconRequest
        var image: Image
        weak var older: Entry?
        var newer: Entry?

        init(request: AppIconRequest, image: Image) {
            self.request = request
            self.image = image
        }
    }

    private var entries: [AppIconRequest: Entry] = [:]
    private var oldest: Entry?
    private var newest: Entry?
    private let capacity: Int

    init(capacity: Int = 256) { self.capacity = capacity }

    func image(for request: AppIconRequest) -> Image? {
        guard let entry = entries[request] else { return nil }
        makeNewest(entry)
        return entry.image
    }

    func insert(_ image: Image, for request: AppIconRequest) {
        guard capacity > 0 else { return }
        if let entry = entries[request] {
            entry.image = image
            makeNewest(entry)
            return
        }
        if entries.count == capacity, let oldest {
            unlink(oldest)
            entries.removeValue(forKey: oldest.request)
        }
        let entry = Entry(request: request, image: image)
        entries[request] = entry
        append(entry)
    }

    private func makeNewest(_ entry: Entry) {
        guard entry !== newest else { return }
        unlink(entry)
        append(entry)
    }

    private func unlink(_ entry: Entry) {
        if let older = entry.older { older.newer = entry.newer } else { oldest = entry.newer }
        if let newer = entry.newer { newer.older = entry.older } else { newest = entry.older }
        entry.older = nil
        entry.newer = nil
    }

    private func append(_ entry: Entry) {
        entry.older = newest
        newest?.newer = entry
        newest = entry
        if oldest == nil { oldest = entry }
    }
}
