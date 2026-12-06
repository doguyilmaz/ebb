import EbbCore
import Foundation
@testable import EbbDesktop

@MainActor
enum OverviewFixture {
    static func map(at path: String = "/SampleDisk") throws -> DiskSlice {
        let encoded = String(decoding: try JSONEncoder().encode(path), as: UTF8.self)
        return try JSONDecoder().decode(DiskSlice.self, from: Data(#"{"path":\#(encoded),"root":{"id":0,"name":"SampleDisk","kind":0,"alloc":12000000000,"unique":12000000000,"files":12345,"children":[{"id":1,"name":"Projects","kind":0,"alloc":7000000000,"unique":7000000000,"files":6000},{"id":2,"name":"Library","kind":0,"alloc":3000000000,"unique":3000000000,"files":4000},{"id":3,"name":"Downloads","kind":0,"alloc":2000000000,"unique":2000000000,"files":2345}]}}"#.utf8))
    }

    static func store(slice: DiskSlice? = nil) throws -> EbbStore {
        let store = CleanupWorkspaceFixture.store()
        store.reclaimable = 1_912_602_624
        store.connection = .ready(try EbbClient(baseURL: URL(string: "http://127.0.0.1:47439/api/v1")!, token: "owned-fixture"))
        let snapshot = Meta(id: "owned", time: "2026-11-15T12:00:00Z", root: slice?.path ?? "/SampleDisk", used: 480_000_000_000, free: 20_000_000_000, scanned: slice?.root?.alloc ?? 12_000_000_000, dirs: slice == nil ? 120 : UInt64((slice?.root?.children?.count ?? 0) + 1), files: slice?.root?.files ?? 12_345)
        store.status = Status(version: "1.0.0", scan: .init(running: false), last: snapshot, defaultRoot: snapshot.root, fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
        store.volume = StorageBreakdown(capacity: 500_000_000_000, used: snapshot.used, free: snapshot.free, scanned: snapshot.scanned, fullDiskAccess: true)
        store.overviewReads = Dictionary(uniqueKeysWithValues: OverviewReadPart.allCases.map { ($0, .ready) })
        store.overviewSlice = try map()
        store.ages = try JSONDecoder().decode(AgeDistribution.self, from: Data(#"{"path":"/SampleDisk","buckets":[{"label":"Today","days":1,"bytes":900000000},{"label":"This week","days":7,"bytes":1500000000},{"label":"This month","days":30,"bytes":1200000000},{"label":"1–3 months","days":90,"bytes":800000000},{"label":"3–12 months","days":365,"bytes":2000000000},{"label":"1–3 years","days":1095,"bytes":3000000000},{"label":"Over 3 years","days":0,"bytes":2600000000}]}"#.utf8))
        if let slice {
            store.overviewSlice = slice
            let descriptions = [("Today", 1, 9), ("This week", 7, 15), ("This month", 30, 12), ("1–3 months", 90, 8), ("3–12 months", 365, 20), ("1–3 years", 1095, 30), ("Over 3 years", 0, 26)]
            var used: UInt64 = 0
            let buckets: [[String: Any]] = descriptions.enumerated().map { index, item in
                let bytes = index == descriptions.count - 1 ? snapshot.scanned - used : snapshot.scanned * UInt64(item.2) / 120
                used += bytes
                return ["label": item.0, "days": item.1, "bytes": bytes]
            }
            store.ages = try JSONDecoder().decode(AgeDistribution.self, from: JSONSerialization.data(withJSONObject: ["path": slice.path, "buckets": buckets]))
        }
        return store
    }
}
