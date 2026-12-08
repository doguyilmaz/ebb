import EbbCore
import SwiftUI

enum DiskComposition {
    static func segments(_ disk: StorageBreakdown, apps: UInt64, cleanable: UInt64) -> [DiskSegment] {
        let appPart = min(apps, disk.scanned)
        let cleanPart = min(cleanable, disk.scanned - appPart)
        let rest = disk.scanned - appPart - cleanPart
        let others = disk.others.reduce(UInt64(0)) { $0 + $1.used }
        let known = disk.systemUsed + others + disk.scanned + disk.notVisible + disk.free
        let system = disk.systemUsed + others + (disk.capacity > known ? disk.capacity - known : 0)
        return [
            DiskSegment(id: "system", title: "macOS", bytes: system, color: EbbTheme.palette[6]),
            DiskSegment(id: "apps", title: "Apps", bytes: appPart, color: EbbTheme.palette[0]),
            DiskSegment(id: "clean", title: "Can be cleaned", bytes: cleanPart, color: EbbTheme.palette[2]),
            DiskSegment(id: "rest", title: "Everything else", bytes: rest, color: EbbTheme.palette[3]),
            DiskSegment(id: "hidden", title: "Not visible", bytes: disk.notVisible, color: EbbTheme.control),
            DiskSegment(id: "free", title: "Free", bytes: disk.free, color: EbbTheme.tide.opacity(0.19))
        ].filter { $0.bytes > 0 }
    }
}
