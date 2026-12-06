import Combine
import EbbRuntime
import Foundation

@MainActor
final class SystemActivityProcessState: ObservableObject {
    @Published var rank: SystemActivityProcessRank = .cpu
    var selections: [SystemActivityProcessRank: Set<SystemActivityProcessID>] = [:]
    var viewports: [SystemActivityProcessRank: SystemActivityProcessViewport] = [:]
    private var owner: UUID?
    private var copier: ((SystemActivityProcessRank) -> Void)?
    func admit() -> UUID { let id = UUID(); owner = id; copier = nil; return id }
    func owns(_ id: UUID) -> Bool { owner == id }
    func installCopy(_ id: UUID, action: @escaping (SystemActivityProcessRank) -> Void) { if owns(id) { copier = action } }
    func copyReadings(for rank: SystemActivityProcessRank) { if self.rank == rank { copier?(rank) } }
    func retire(_ id: UUID) { if owner == id { owner = nil; copier = nil } }
}
