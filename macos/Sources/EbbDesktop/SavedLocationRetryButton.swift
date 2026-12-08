import SwiftUI

struct SavedLocationRetryButton: View {
    @ObservedObject var live: LiveScanState
    let recheck: () -> Void

    var body: some View {
        Button(action: recheck) {
            Text(live.checkingSavedLocation ? "Checking…" : "Check connection")
                .frame(minWidth: 106)
        }.disabled(live.checkingSavedLocation)
            .help("Verifies the saved location before reading its current files.")
    }
}
