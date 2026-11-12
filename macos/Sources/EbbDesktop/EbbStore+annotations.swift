import EbbCore
import Foundation

extension EbbStore {
    @discardableResult
    func ignore(_ finding: FindingView, undo: Bool? = nil) async -> Bool {
        guard let client else { return false }
        do {
            if undo ?? finding.ignored {
                var encoded = finding.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? finding.id
                encoded = encoded.replacingOccurrences(of: "/", with: "%2F")
                let response: EmptyResponse = try await client.delete("/ignores/\(encoded)")
                _ = response
            } else {
                let response: EmptyResponse = try await client.post("/ignores", body: ["findingId": finding.id])
                _ = response
            }
            selectedFindings.remove(finding.id)
            invalidateResults()
            await load(force: true)
            return true
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
            return false
        }
    }
}
