import Foundation

@MainActor
final class PageLoadState {
    var task: Task<Void, Never>?
    var request = UUID()
    var loadedSections: Set<SidebarSection> = []
    var folders: [String: FolderSnapshot] = [:]
    var folderOrder: [String] = []
}
