import EbbCore
import Foundation

extension EbbStore {
    @discardableResult
    func ignore(_ finding: FindingView, undo: Bool? = nil, onSaved: ((Bool) -> Void)? = nil) async -> Bool {
        guard let client else { return false }
        let undo = undo ?? finding.ignored
        do {
            if undo {
                var encoded = finding.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? finding.id
                encoded = encoded.replacingOccurrences(of: "/", with: "%2F")
                let response: EmptyResponse = try await client.delete("/ignores/\(encoded)")
                _ = response
            } else {
                let response: EmptyResponse = try await client.post("/ignores", body: ["findingId": finding.id])
                _ = response
            }
            guard self.client === client, !Task.isCancelled else { return false }
            selectedFindings.remove(finding.id)
            onSaved?(!undo)
            invalidateResults()
            await load(force: true)
            return self.client === client && !Task.isCancelled
        } catch {
            if !Task.isCancelled, self.client === client { self.error = error.localizedDescription }
            return false
        }
    }
}
