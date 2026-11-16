import EbbCore
import Foundation

extension Target {
    var cleanupLocationName: String {
        guard (path as NSString).isAbsolutePath else { return path }
        let url = URL(fileURLWithPath: path)
        let parent = url.deletingLastPathComponent().lastPathComponent
        return parent.isEmpty || parent == "/" ? url.lastPathComponent : parent + " / " + url.lastPathComponent
    }
}
