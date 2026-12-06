import EbbRuntime
import Foundation

extension EbbNativeSmoke {
    static func checkSpotlightFolderRequest() async throws {
        try check(ProcessInfo.processInfo.environment["EBB_SANDBOX"] != "1","The explicit owned-folder system probe is unavailable in Demo")
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("ebb-native-spotlight-"+UUID().uuidString,isDirectory:true).resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer{try? FileManager.default.removeItem(at:root)}
        let file=root.appendingPathComponent("A+B & owned report.txt"),bytes=Data("ebb owns this temporary Spotlight request fixture.\n".utf8)
        try bytes.write(to:file)
        let service=MaintenanceService(),folder=try await service.reviewSpotlightFolder(root)
        try await service.run(.spotlightFolder(folder))
        try check(try Data(contentsOf:file)==bytes,"Spotlight request changed fixture bytes")
        let after=try await service.reviewSpotlightFolder(root)
        try check(after==folder,"Spotlight request changed the selected directory identity")
        print("ok    real mdimport returned zero for the owned temporary folder; fixture bytes and directory identity preserved")
        print("ok    request acknowledgement only; search-result completeness and global index repair are not asserted")
    }
}
