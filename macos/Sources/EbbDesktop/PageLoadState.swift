import EbbCore
import Foundation

@MainActor
final class PageLoadState {
    var task: Task<Void, Never>?
    var request = UUID()
    var activeSection: SidebarSection?
    var loadedSections: Set<SidebarSection> = []
    var folders: [FilePathKey: DiskSlice] = [:]
    var folderOrder: [FilePathKey] = []
}
