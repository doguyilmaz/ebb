import EbbCore
import SwiftUI

struct DiskTreemapView: View {
    let root: DiskNode
    let base: String
    let unique: Bool
    let age: Bool
    let now: Double
    let open: (String) -> Void
    let select: (String) -> Void
    let inspect: (String) -> Void
    var escape: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NativeDiskMap(configuration: DiskMapConfiguration(root: root, base: base, mode: .treemap, unique: unique, age: age, now: now, canGoUp: false, reduceMotion: reduceMotion), open: open, select: select, inspect: inspect, escape: escape)
    }
}
