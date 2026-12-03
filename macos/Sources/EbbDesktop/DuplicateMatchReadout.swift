import SwiftUI

struct DuplicateMatchReadout: NSViewRepresentable {
    let fileBytes: UInt64
    let recoverable: UInt64?

    func makeNSView(context: Context) -> DuplicateMatchReadoutView { DuplicateMatchReadoutView() }

    func updateNSView(_ view: DuplicateMatchReadoutView, context: Context) {
        let size = "\(DiskFormat.bytes(fileBytes)) each"
        view.configure(size: size, amount: recoverable.map { DiskFormat.bytes($0) }, zeroSavings: recoverable == 0)
    }
}
