import EbbCore
import SwiftUI

struct SunburstChart: View {
    let root: DiskNode
    let base: String
    let unique: Bool
    let age: Bool
    let now: Double
    let canGoUp: Bool
    let open: (String) -> Void
    @Binding var cleanupSelection: FilePathSet
    let inspect: (String) -> Void
    var escape: (() -> Void)? = nil
    var showContents: ((String) -> Void)? = nil
    var hoverLink: DiskMapHoverState? = nil
    var interactionRevision = 0
    var allowsLiveFileActions: () -> Bool = { true }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NativeDiskMap(configuration: DiskMapConfiguration(root: root, base: base, mode: .sunburst, unique: unique, age: age, now: now, canGoUp: canGoUp, reduceMotion: reduceMotion, interactionRevision: interactionRevision), open: open, cleanupSelection: $cleanupSelection, inspect: inspect, escape: escape, showContents: showContents, hoverLink: hoverLink, allowsLiveFileActions: allowsLiveFileActions)
    }
}
