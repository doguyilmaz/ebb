import EbbCore
import SwiftUI

struct DiskTreemapView: View {
    let root: DiskNode
    let base: String
    let unique: Bool
    let age: Bool
    let now: Double
    let open: (String) -> Void
    @Binding var cleanupSelection: Set<String>
    let inspect: (String) -> Void
    var escape: (() -> Void)? = nil
    var showContents: ((String) -> Void)? = nil
    var canGoUp = false
    var hoverLink: DiskMapHoverState? = nil
    var interactionRevision = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NativeDiskMap(configuration: DiskMapConfiguration(root: root, base: base, mode: .treemap, unique: unique, age: age, now: now, canGoUp: canGoUp, reduceMotion: reduceMotion, interactionRevision: interactionRevision), open: open, cleanupSelection: $cleanupSelection, inspect: inspect, escape: escape, showContents: showContents, hoverLink: hoverLink)
    }
}
