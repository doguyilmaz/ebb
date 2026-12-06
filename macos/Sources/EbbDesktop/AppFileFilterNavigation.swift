import Foundation

struct AppFileFilterNavigation {
    var filter = AppFileFilter() {
        didSet {
            if filter != Self.selectedFilter { previousFilter = nil }
        }
    }
    private var previousFilter: AppFileFilter?
    private static let selectedFilter = AppFileFilter(scope: .selected)

    func selectionLink(hiddenCount: Int) -> String? {
        if previousFilter != nil { return "Back to filter" }
        return hiddenCount > 0 ? "Show \(hiddenCount.formatted()) hidden" : nil
    }

    mutating func toggleSelectionView() {
        if let previousFilter {
            self.previousFilter = nil
            filter = previousFilter
        } else if filter != Self.selectedFilter {
            previousFilter = filter
            filter = Self.selectedFilter
        }
    }
}
