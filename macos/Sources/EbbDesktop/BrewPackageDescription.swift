import SwiftUI

struct BrewPackageDescription: View {
    let text: String
    @State private var truncated = false
    @State private var showingFullDescription = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Description").font(.system(size: 13, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if truncated {
                    Button { showingFullDescription = true } label: { Text("Read full description").foregroundStyle(EbbTheme.tide) }
                        .buttonStyle(.borderless).font(.system(size: 13))
                        .popover(isPresented: $showingFullDescription) {
                            BrewPackageNotes(text: text, title: "Package description")
                        }
                }
            }.frame(height: 20)
            BoundedText(text: text, font: .system(size: 15), maxLines: 4, truncated: $truncated)
        }.onChange(of: truncated) { overflow in
            if !overflow { showingFullDescription = false }
        }
    }
}
