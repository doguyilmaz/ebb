enum DuplicateMatchOrder: String, CaseIterable, Identifiable {
    case space, name, copies
    var id: Self { self }
    var title: String {
        switch self { case .space: return "Extra space"; case .name: return "Name"; case .copies: return "Copies" }
    }
}
