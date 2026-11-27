struct ContentsSort: Hashable {
    let order: ExploreFolderOrder
    let unique: Bool

    init(order: ExploreFolderOrder, unique: Bool) {
        self.order = order
        self.unique = order == .largest && unique
    }
}
