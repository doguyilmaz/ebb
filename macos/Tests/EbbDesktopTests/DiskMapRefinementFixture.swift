import EbbCore
import Foundation
@testable import EbbDesktop

enum DiskMapRefinementFixture {
    static func configuration(mode: ExplorerMode = .sunburst, unique: Bool = false, age: Bool = false, reduceMotion: Bool = true) throws -> DiskMapConfiguration {
        let json = #"{"id":0,"name":"SampleDisk","kind":0,"alloc":1000,"unique":700,"files":6,"children":[{"id":6,"name":"Empty","kind":0,"alloc":0,"unique":0,"files":0},{"id":1,"name":"Shared.dat","kind":1,"alloc":200,"unique":0,"files":1,"modified":1780000000},{"id":2,"name":"Work","kind":0,"alloc":500,"unique":400,"files":1,"modified":1790000000,"children":[{"id":5,"name":"report.bin","kind":1,"alloc":500,"unique":400,"files":1,"modified":1790000000}]},{"id":0,"name":"2 small files","kind":4,"alloc":100,"unique":100,"files":2,"modified":1700000000},{"id":4294967295,"name":"other","kind":3,"alloc":200,"unique":200,"files":2,"other":2,"modified":1760000000}]}"#
        return DiskMapConfiguration(root: try JSONDecoder().decode(DiskNode.self, from: Data(json.utf8)), base: "/SampleDisk", mode: mode, unique: unique, age: age, now: 1_800_000_000, canGoUp: false, reduceMotion: reduceMotion)
    }
}
