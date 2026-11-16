import Darwin
import EbbCore

enum DuplicatePreviewStamp {
    static func matches(_ expected: DuplicateFileStamp, _ info: stat) -> Bool {
        let identity = BackgroundFileIdentity(info)
        // Go os.FileMode uses high bits for setuid/setgid/sticky, rather
        // than the raw POSIX type/mode bits returned by stat.
        var mode = UInt32(info.st_mode & 0o777)
        if info.st_mode & S_ISUID != 0 { mode |= 1 << 23 }
        if info.st_mode & S_ISGID != 0 { mode |= 1 << 22 }
        if info.st_mode & S_ISVTX != 0 { mode |= 1 << 20 }
        return info.st_mode & S_IFMT == S_IFREG && expected.dev == Int64(identity.device) && expected.ino == identity.inode
            && expected.size == identity.size && expected.modified == identity.modified && expected.changed == identity.changed
            && expected.mode == mode && expected.links == UInt64(info.st_nlink)
    }
}
