import SwiftUI

struct EbbSearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        NativeSearchField(prompt: prompt, text: $text).frame(height: SearchFieldControl.height)
    }
}
