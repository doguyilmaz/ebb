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
            EbbPageHeading(title: "Apps", subtitle: "\(store.apps.count) installed \(store.apps.count == 1 ? "app" : "apps") and the data they keep in your Library.").padding(22)
            if !store.apps.isEmpty { AppsStorageSummary(apps: store.apps).padding(.horizontal, 22).padding(.bottom, 18) }
            HStack {
                EbbSearchField(prompt: "Find an app", text: $filter).frame(maxWidth: 380)
                Spacer()
                ForEach(["total", "library", "name"], id: \.self) { value in
                    Button(["total": "Size", "library": "Library data", "name": "Name"][value]!) { sort = value }
                        .buttonStyle(EbbButtonStyle(tone: sort == value ? .primary : .secondary))
                }
            }.padding(.horizontal, 22).padding(.bottom, 16)
            List {
                ForEach(visible, id: \.path) { app in
                    InstalledAppRow(store: store, app: app).padding(.vertical, 4).modifier(EbbListRowSurface())
                        .listRowInsets(EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14)).listRowBackground(Color.clear)
                }
                if visible.isEmpty && !store.loading {
                    Text(store.apps.isEmpty ? "Apps appear after a scan includes your Applications folders." : "No matching apps.")
                        .foregroundStyle(.secondary).padding(24)
                }
            }.listStyle(.plain).modifier(EbbListSurface())

        }
    }
}
