import EbbCore
import SwiftUI

struct FindingsSafetyPicker: View {
    let findings: [FindingView]
    @Binding var selection: String
    private let kinds = ["all", "regenerable", "caution", "user-data"]
    private let titles = ["All files", "App-generated", "Review first", "Personal files"]
    private var visible: [FindingView] {
        findings.filter { selection == "all" || $0.safety == selection || (selection == "user-data" && ($0.safety == "system" || $0.safety == "userdata")) }
    }

    var body: some View {
        HStack(spacing: 20) {
            Picker("File groups", selection: $selection) {
                ForEach(kinds.indices, id: \.self) { index in Text(titles[index]).tag(kinds[index]) }
            }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 620)
            Spacer(minLength: 0)
            Text(DiskFormat.bytes(visible.reduce(0) { $0 + $1.bytes })).font(.system(size: 19, weight: .medium)).monospacedDigit().fixedSize()
        }
    }
}
