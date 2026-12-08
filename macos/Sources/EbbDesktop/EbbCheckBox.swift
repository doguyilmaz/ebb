import SwiftUI

struct EbbCheckBox: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(title, isOn: $isOn).toggleStyle(.checkbox).labelsHidden()
            .accessibilityLabel(title)
    }
}
