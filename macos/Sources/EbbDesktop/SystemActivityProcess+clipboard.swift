import EbbRuntime
import Foundation

extension SystemActivityProcess {
    @MainActor var clipboardReading: String {
        [name, String(id.pid), SystemActivityFormat.percent(cpuPercent.map { $0 / 100 }), SystemActivityFormat.memory(residentBytes)]
            .map { value in
                value.contains(where: { "\t\r\n\"".contains($0) }) ? "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : value
            }.joined(separator: "\t")
    }
}
