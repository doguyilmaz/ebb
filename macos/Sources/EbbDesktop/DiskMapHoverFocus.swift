import EbbCore

struct DiskMapHoverFocus {
    let item: DiskMapHoverItem
    let node: DiskNode
    let lease: DiskMapHoverLease
    var fromKeyboard = false
}
