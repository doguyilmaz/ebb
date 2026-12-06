import Foundation

enum PackageScope: String, CaseIterable {
    case all, projects, cache
    var title: String {
        switch self { case .all: "All packages"; case .projects: "Project dependencies"; case .cache: "Bun cache" }
    }
}
