import Foundation

enum BackgroundLaunchParser {
    static func disabled(_ data: Data, label: String) throws -> Bool? {
        guard data.count <= 1_048_576, let text = String(data: data, encoding: .utf8) else { throw BackgroundControlError.unknownState }
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !lines.isEmpty, lines.count <= 10_002 else { throw BackgroundControlError.unknownState }
        if lines == ["disabled services = {}"] { return nil }
        var entries = lines
        if entries.first == "disabled services = {" {
            guard entries.last == "}" else { throw BackgroundControlError.unknownState }
            entries.removeFirst(); entries.removeLast()
        }
        let pattern = try NSRegularExpression(pattern: #"^("(?:[^"\\]|\\.)*")\s*=>\s*(true|false|disabled|enabled)$"#)
        var result: Bool?, seen = Set<String>()
        for line in entries {
            let range = NSRange(line.startIndex..., in: line)
            guard let match = pattern.firstMatch(in: line, range: range),
                  let keyRange = Range(match.range(at: 1), in: line), let valueRange = Range(match.range(at: 2), in: line),
                  let encoded = ("[" + line[keyRange] + "]").data(using: .utf8),
                  let keys = try JSONSerialization.jsonObject(with: encoded) as? [String], let key = keys.first,
                  seen.insert(key).inserted else { throw BackgroundControlError.unknownState }
            if key == label { result = ["true", "disabled"].contains(String(line[valueRange])) }
        }
        return result
    }
    static func registration(_ output: OwnedProcessOutput, definition: BackgroundDefinition) throws -> Data? {
        if output.status == 3 || output.status == 113 { return nil }
        guard output.status == 0, output.output.count <= 1_048_576,
              let value = try? PropertyListSerialization.propertyList(from: output.output, options: [], format: nil) as? [String: Any],
              value["Label"] as? String == definition.label else { throw BackgroundControlError.unknownState }
        let invocation = try BackgroundInvocation.read(value)
        guard invocation.digest == definition.invocation else { throw BackgroundControlError.staleReview }
        return invocation.digest
    }
}
