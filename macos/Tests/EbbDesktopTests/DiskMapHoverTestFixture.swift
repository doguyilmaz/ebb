import EbbCore
import Foundation

enum DiskMapHoverTestFixture {
    static func slice(workID: Int = 2) throws -> DiskSlice {
        let text = #"{"path":"/SampleDisk","root":{"id":0,"name":"SampleDisk","kind":0,"alloc":1000,"unique":700,"files":6,"children":[{"id":6,"name":"Empty","kind":0,"alloc":0,"unique":0,"files":0},{"id":1,"name":"Shared.dat","kind":1,"alloc":200,"unique":0,"files":1},{"id":WORKID,"name":"Work","kind":0,"alloc":500,"unique":400,"files":1,"children":[{"id":5,"name":"report.bin","kind":1,"alloc":500,"unique":400,"files":1}]},{"id":0,"name":"2 small files","kind":4,"alloc":100,"unique":100,"files":2},{"id":4294967295,"name":"other","kind":3,"alloc":200,"unique":200,"files":2,"other":2}]}}"#
        return try JSONDecoder().decode(DiskSlice.self, from: Data(text.replacingOccurrences(of: "WORKID", with: String(workID)).utf8))
    }
}
