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
            description.lineLimit(4).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    GeometryReader { preview in
                        description.fixedSize(horizontal: false, vertical: true)
                            .hidden().accessibilityHidden(true)
                            .background {
                                GeometryReader { full in
                                    Color.clear.preference(key: BrewDescriptionOverflow.self,
                                        value: full.size.height > preview.size.height + 0.5)
                                }
                            }
                    }
                }
        }.onPreferenceChange(BrewDescriptionOverflow.self) { overflow in
            truncated = overflow
            if !overflow { showingFullDescription = false }
        }
    }

    private var description: some View { Text(text).font(.system(size: 15)) }
}

private struct BrewDescriptionOverflow: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}
