import Combine
import EbbCore
import Foundation

@MainActor
final class ConnectionDisksState: ObservableObject {
    struct Reading {
        let id: UUID
        let shortcuts: DiskShortcuts
    }

    enum Phase {
        case idle
        case reading(DiskShortcuts?, request: UUID?)
        case ready(Reading)
        case failed(DiskShortcuts?)

        var displayed: DiskShortcuts? {
            switch self {
            case .idle: nil
            case .reading(let previous, _), .failed(let previous): previous
            case .ready(let reading): reading.shortcuts
            }
        }

        var isReading: Bool {
            if case .reading = self { true } else { false }
        }

        var didFail: Bool {
            if case .failed = self { true } else { false }
        }
    }

    @Published private(set) var phase: Phase = .idle

    func ready(for client: EbbClient?) -> Reading? {
        guard case .ready(let reading) = phase, reading.shortcuts.owner === client else { return nil }
        return reading
    }

    func invalidate() {
        phase = .reading(phase.displayed, request: nil)
    }

    func load(from client: EbbClient?, visible: Bool) async {
        guard !Task.isCancelled else { return }
        guard let client else { phase = .idle; return }
        if let displayed = phase.displayed, displayed.owner !== client { phase = .idle }
        guard visible, ready(for: client) == nil else { return }
        let previous = phase.displayed
        let request = UUID()
        phase = .reading(previous, request: request)
        do {
            let shortcuts = try await DiskShortcuts.load(from: client)
            guard owns(request), !Task.isCancelled else { return }
            phase = .ready(Reading(id: request, shortcuts: shortcuts))
        } catch {
            guard owns(request), !Task.isCancelled else { return }
            phase = .failed(previous)
        }
    }

    func activate(_ disk: MountedDisk, readingID: UUID, in store: EbbStore) async {
        guard let current = ready(for: store.client), current.id == readingID,
              current.shortcuts.rows.contains(disk) else { return }
        await current.shortcuts.activate(disk, in: store)
    }

    private func owns(_ request: UUID) -> Bool {
        if case .reading(_, let current) = phase { current == request } else { false }
    }
}
