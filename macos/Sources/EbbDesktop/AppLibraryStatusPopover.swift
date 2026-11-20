import EbbCore
import SwiftUI

struct AppLibraryStatusPopover: View {
    let catalogue: ApplicationCatalogue
    @ObservedObject var freshness: AppLibraryFreshnessState
    let chosenPaths: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("App library").font(.system(size: 18, weight: .semibold))
            Text(freshness.phase.message).font(.system(size: 14)).lineLimit(2).frame(height: 40, alignment: .topLeading)
            Divider()
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let details = freshness.phase.details {
                        DisclosureGroup("More details") { Text(details).font(.system(size: 14)).textSelection(.enabled).padding(.top, 8) }.font(.system(size: 14))
                    }
                    Text("Locations").font(.system(size: 14, weight: .semibold))
                    ForEach(Array(Set(catalogue.locations + chosenPaths)).sorted(), id: \.self) { path in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(path).font(.system(size: 14)).textSelection(.enabled)
                            if freshness.omittedPaths.contains(path) { Text("Use manual refresh for this location").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary) }
                        }
                    }
                    if !catalogue.complete { Text("This library is a partial result.").font(.system(size: 14, weight: .medium)).foregroundStyle(EbbTheme.orange) }
                    ForEach(Array((freshness.issues.isEmpty ? catalogue.issues : freshness.issues).enumerated()), id: \.offset) { _, issue in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(issue.path).font(.system(size: 13, weight: .medium)).textSelection(.enabled)
                            Text(issue.message).font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 14)
            }
            Divider()
            Text("You can refresh manually at any time. Removal has a separate review.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(22).frame(width: 430, height: 420).background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
            .modifier(PopoverInitialFocusReset())
    }
}
