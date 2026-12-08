import SwiftUI

struct DuplicateLocationSheet: View {
    struct Selection: Identifiable {
        let path: String
        let title: String
        var id: String { path }
    }

    let selection: Selection
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(selection.title).font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
            PathDetailLocation(path: selection.path, showsFullPath: true)
            HStack {
                Spacer(minLength: 0)
                Button("Done", action: close).keyboardShortcut(.cancelAction)
            }
        }.padding(22).frame(width: 420, alignment: .leading)
    }
}
