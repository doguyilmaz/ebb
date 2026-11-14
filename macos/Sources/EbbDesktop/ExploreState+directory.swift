import EbbCore
import Foundation

extension ExploreState {
    func loadDirectory(client: EbbClient, key: String, query: String, debounce: Bool = false, force: Bool = false) async {
        if !force, case .loaded(let loadedKey, _) = directory, loadedKey == key { return }
        let request = UUID()
        directoryRequest = request
        directory = .loading(key: key, previous: directory.response)
        do {
            // Coalesce typing, rather than enumerating a folder per keystroke.
            if debounce { try await Task.sleep(nanoseconds: 150_000_000) }
            let response: DirectoryResponse = try await client.get(query)
            try Task.checkCancellation()
            guard directoryRequest == request else { return }
            directory = .loaded(key: key, response: response)
        } catch {
            guard directoryRequest == request else { return }
            if Task.isCancelled { directory = .idle }
            else { directory = .failed(key: key, message: error.localizedDescription) }
        }
    }
}
