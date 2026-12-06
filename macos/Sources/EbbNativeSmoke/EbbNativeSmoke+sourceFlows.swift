import EbbCore
import Foundation

extension EbbNativeSmoke {
    static func prepareSourceFlowFixture(_ root: URL) throws {
        try Data(repeating:11,count:1<<20).write(to:root.appendingPathComponent("native-root-file.bin"))
        for index in 0..<15 {
            let folder=root.appendingPathComponent("flow-location-\(index)",isDirectory:true)
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            try Data(repeating:UInt8(index+1),count:65536+index*4096).write(to:folder.appendingPathComponent("file.data"))
        }
    }
    static func checkSourceFlows(_ client:EbbClient,status:Status,root:URL) async throws {
        let graph:SourceGraph=try await client.get("/sources")
        // This owned fixture creates ordinary independent files; the scan has
        // no hardlinks/clones kept outside its root, so both bases coincide.
        try check(graph.total==status.last?.scanned,"Source flows lost storage from the complete fixture scan")
        for column in 0..<3 {
            try check(graph.nodes.filter{$0.column==column}.reduce(UInt64(0)){$0+$1.bytes}==graph.total,"Source column does not conserve mapped storage")
        }
        for node in graph.nodes {
            if node.column>0 {try check(graph.links.filter{$0.to==node.id}.reduce(UInt64(0)){$0+$1.bytes}==node.bytes,"Source node lost incoming storage")}
            if node.column<2 {try check(graph.links.filter{$0.from==node.id}.reduce(UInt64(0)){$0+$1.bytes}==node.bytes,"Source node lost outgoing storage")}
        }
        let summary=graph.nodes.first{$0.id=="p:other-locations"}
        try check(summary?.path.map{URL(fileURLWithPath:$0).resolvingSymlinksInPath()}==root,"Root files and smaller folders need a browseable source summary")
        print("ok    exact-package sources preserve root files, smaller locations and every column/node link total")
    }
}
