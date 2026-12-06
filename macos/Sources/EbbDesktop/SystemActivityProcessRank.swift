enum SystemActivityProcessRank: String, CaseIterable {
    case cpu, memory
    var title: String { self == .cpu ? "CPU" : "Memory" }
}
