import EbbCore
import SwiftUI

struct InstalledAppsView: View {
    @ObservedObject var store: EbbStore
    @AppStorage("apps.filter") private var filter = ""
    @AppStorage("apps.sort") private var sort = "total"

    private var visible: [InstalledApp] {
        store.apps.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) || $0.bundleId.localizedCaseInsensitiveContains(filter) }.sorted {
            if sort == "name" { return $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return sort == "library" ? $0.leftoverBytes > $1.leftoverBytes : $0.bytes + $0.leftoverBytes > $1.bytes + $1.leftoverBytes
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            EbbPageHeading(title: "Apps", subtitle: "\(store.apps.count) installed apps and the data they keep in your Library.").padding(22)
            HStack {
                EbbSearchField(prompt: "Find an app", text: $filter).frame(maxWidth: 380)
                Spacer()
                ForEach(["total", "library", "name"], id: \.self) { value in
                    Button(["total": "Size", "library": "Library data", "name": "Name"][value]!) { sort = value }
                        .buttonStyle(EbbButtonStyle(tone: sort == value ? .primary : .secondary))
                }
            }.padding(.horizontal, 22).padding(.bottom, 16)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(visible, id: \.path) { app in InstalledAppRow(store: store, app: app) }
                    if visible.isEmpty && !store.loading {
                        Text(store.apps.isEmpty ? "Apps appear after a scan includes your Applications folders." : "No matching apps.")
                            .foregroundStyle(EbbTheme.muted).padding(40)
                    }
                }.padding(.horizontal, 22)
            }
        }
    }
}
