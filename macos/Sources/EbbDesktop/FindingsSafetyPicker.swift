import EbbCore
import SwiftUI

struct FindingsSafetyPicker: View {
    let findings: [FindingView]
    @Binding var selection: String
    private var visible: [FindingView] {
        findings.filter { selection == "all" || $0.safety == selection || (selection == "user-data" && ($0.safety == "system" || $0.safety == "userdata")) }
    }

    var body: some View {
        HStack(spacing: 20) {
            NativeSafetyPicker(selection: $selection).frame(maxWidth: 620).frame(height: 30)
            Spacer(minLength: 0)
            Text(DiskFormat.bytes(visible.reduce(0) { $0 + $1.bytes })).font(.system(size: 19, weight: .medium)).monospacedDigit().fixedSize()
        }
    }
}
