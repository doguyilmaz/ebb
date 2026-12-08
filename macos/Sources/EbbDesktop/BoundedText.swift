import SwiftUI

struct BoundedText: View {
    let text: String
    let font: Font
    let maxLines: Int
    var expanded = false
    @Binding var truncated: Bool

    var body: some View {
        Text(text).font(font).lineLimit(expanded ? nil : maxLines)
            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if !expanded {
                    GeometryReader { preview in
                        Text(text).font(font).lineLimit(maxLines + 1).fixedSize(horizontal: false, vertical: true)
                            .hidden().accessibilityHidden(true)
                            .background {
                                GeometryReader { nextLine in
                                    Color.clear.preference(key: TextLineOverflow.self,
                                        value: nextLine.size.height > preview.size.height + 0.5)
                                }
                            }
                    }
                }
            }.onPreferenceChange(TextLineOverflow.self) { if !expanded { truncated = $0 } }
    }
}

private struct TextLineOverflow: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}
