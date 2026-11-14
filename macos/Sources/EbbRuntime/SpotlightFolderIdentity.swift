import Darwin
import Foundation

enum SpotlightFolderIdentity {
    static func capture(_ url: URL) throws -> SpotlightFolder {
        guard url.isFileURL, url.path.hasPrefix("/"), !url.path.contains("\0") else { throw MaintenanceError.folderUnavailable }
        let canonical=url.resolvingSymlinksInPath().standardizedFileURL
        let info=try inspect(canonical)
        return SpotlightFolder(url:canonical,device:UInt64(truncatingIfNeeded:info.st_dev),inode:UInt64(info.st_ino))
    }
    static func validate(_ folder: SpotlightFolder) throws {
        do {
            let info=try inspect(folder.url)
            guard UInt64(truncatingIfNeeded:info.st_dev)==folder.device,UInt64(info.st_ino)==folder.inode else { throw MaintenanceError.folderChanged }
        } catch { throw MaintenanceError.folderChanged }
    }
    private static func inspect(_ url: URL) throws -> stat {
        var info=stat()
        guard lstat(url.path,&info)==0,(info.st_mode & mode_t(S_IFMT))==mode_t(S_IFDIR),access(url.path,R_OK|X_OK)==0 else {throw MaintenanceError.folderUnavailable}
        return info
    }
}
