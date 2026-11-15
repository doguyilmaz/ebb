import CryptoKit
import Foundation

struct BackgroundInvocation {
    let program: String
    let digest: Data
    static func read(_ value: [String: Any]) throws -> BackgroundInvocation {
        let arguments: [String]
        if let raw = value["ProgramArguments"] { guard let array = raw as? [String] else { throw BackgroundControlError.unknownState }; arguments = array }
        else { arguments = [] }
        guard arguments.count <= 512, arguments.allSatisfy({ !$0.utf8.contains(0) }), arguments.reduce(0, { $0 + $1.utf8.count }) <= 65_536,
              let program = (value["Program"] as? String).flatMap({ $0.isEmpty ? nil : $0 }) ?? arguments.first,
              program.hasPrefix("/"), program.utf8.count <= 4096, !program.utf8.contains(0) else { throw BackgroundControlError.unknownState }
        // Launchctl may include inherited environment entries. The complete selected
        // on-disk configuration is independently fingerprinted, not shown or logged.
        let data = try JSONSerialization.data(withJSONObject: ["program": program, "arguments": arguments], options: [.sortedKeys])
        return BackgroundInvocation(program: program, digest: Data(SHA256.hash(data: data)))
    }
}
