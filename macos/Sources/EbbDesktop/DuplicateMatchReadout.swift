import SwiftUI

struct DuplicateMatchReadout: NSViewRepresentable {
    let fileBytes: UInt64
    let recoverable: UInt64?

    func makeNSView(context: Context) -> DuplicateMatchReadoutView { DuplicateMatchReadoutView() }

    func updateNSView(_ view: DuplicateMatchReadoutView, context: Context) {
        let size = "\(DiskFormat.bytes(fileBytes)) each"
        let estimate = recoverable.map { $0 == 0 ? "No estimated savings" : "Est. \(DiskFormat.bytes($0)) savings" }
        view.configure(size: size, estimate: estimate)
    }
}
