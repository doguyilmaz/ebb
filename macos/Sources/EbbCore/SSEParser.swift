import Foundation

struct SSEParser {
    let maximumBytes: Int
    private var name = "message"
    private var data = Data()
    private var hasData = false

    init(maximumBytes: Int = 1_048_576) { self.maximumBytes = maximumBytes }

    mutating func consume(_ line: String) throws -> EbbEvent? {
        if line.isEmpty {
            guard hasData || name != "message" else {
                reset()
                return nil
            }
            let event = EbbEvent(name: name, data: data)
            reset()
            return event
        }
        if line.first == ":" {
            return nil
        }
        let field: String
        let value: String
        if let separator = line.firstIndex(of: ":") {
            field = String(line[..<separator])
            var start = line.index(after: separator)
            if start < line.endIndex, line[start] == " " {
                start = line.index(after: start)
            }
            value = String(line[start...])
        } else {
            field = line
            value = ""
        }
        switch field {
        case "event":
            guard data.count + value.utf8.count <= maximumBytes else { throw EbbClientError.decoding("SSE event exceeds its decoded byte limit") }
            name = value
        case "data":
            let count = data.count + value.utf8.count + (hasData ? 1 : 0)
            guard count + name.utf8.count <= maximumBytes else { throw EbbClientError.decoding("SSE event exceeds its decoded byte limit") }
            if hasData { data.append(0x0A) }
            data.append(contentsOf: value.utf8); hasData = true
        default:
            break
        }
        return nil
    }

    mutating func finish() throws -> EbbEvent? {
        try consume("")
    }

    private mutating func reset() {
        name = "message"
        data.removeAll(keepingCapacity: true); hasData = false
    }
}
