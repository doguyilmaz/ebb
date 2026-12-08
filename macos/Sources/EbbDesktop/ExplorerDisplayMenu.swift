import SwiftUI

struct ExplorerDisplayMenu: View {
    @Binding var unique: Bool
    @Binding var age: Bool

    var body: some View {
        Menu {
            Picker("Space", selection: $unique) { Text("Allocated size").tag(false); Text("Unique size").tag(true) }
            Divider()
            Picker("Color", selection: $age) { Text("Color by folder").tag(false); Text("Color by age").tag(true) }
        } label: { Label("Display", systemImage: "slider.horizontal.3") }.fixedSize()
    }
}
