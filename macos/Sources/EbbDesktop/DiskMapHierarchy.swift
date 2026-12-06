import Foundation

struct DiskMapHierarchy {
    private let parents: [Int]
    private let subtreeEnds: [Int]

    init(_ regions: [DiskMapRegion] = []) {
        var parents = Array(repeating: -1, count: regions.count)
        var ends = Array(repeating: regions.count, count: regions.count)
        var ancestors: [Int] = []
        // Both chart layouts visit a parent before its visible descendants.
        for (index, region) in regions.enumerated() {
            while let ancestor = ancestors.last, regions[ancestor].part.depth >= region.part.depth {
                ends[ancestors.removeLast()] = index
            }
            parents[index] = ancestors.last ?? -1
            ancestors.append(index)
        }
        self.parents = parents
        subtreeEnds = ends
    }

    func related(to index: Int?) -> IndexSet {
        guard let index else { return IndexSet(integersIn: parents.indices) }
        var related = IndexSet(integersIn: index..<subtreeEnds[index])
        var ancestor = parents[index]
        while ancestor >= 0 {
            related.insert(ancestor)
            ancestor = parents[ancestor]
        }
        return related
    }

    func topLevelAncestor(of index: Int) -> Int {
        var root = index
        while parents[root] >= 0 { root = parents[root] }
        return root
    }
}
