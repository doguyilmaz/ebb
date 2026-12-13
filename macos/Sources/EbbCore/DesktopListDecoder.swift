import Foundation

struct DesktopListDecoder {
    let bytes: UnsafeRawBufferPointer
    var offset = 0
    mutating func take(_ n: Int) throws -> Int {
        guard n >= 0 && n <= bytes.count - offset else { throw EbbClientError.invalidResponse }
        defer { offset += n }
        return offset
    }
    mutating func u32() throws -> Int {
        let p = try take(4)
        return Int(UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: p, as: UInt32.self)))
    }
    mutating func u64() throws -> UInt64 {
        let p = try take(8)
        return UInt64(littleEndian: bytes.loadUnaligned(fromByteOffset: p, as: UInt64.self))
    }
    mutating func text() throws -> String {
        let n = try u32()
        if n == 0 { return "" }
        let p = try take(n)
        let source = UnsafeRawBufferPointer(rebasing: bytes[p..<p + n])
        let value: String?
        if #available(macOS 15, *) {
            value = String(validating: source, as: UTF8.self)
        } else {
            value = String(bytes: source, encoding: .utf8)
        }
        guard let value else { throw EbbClientError.invalidResponse }
        return value
    }
    mutating func optional() throws -> String? {
        let s = try text()
        return s.isEmpty ? nil : s
    }
    mutating func parse<T>(kind frame: UInt16, as: T.Type) throws -> T {
        let root = try text()
        let n = try u32()
        guard n <= 5000 else { throw EbbClientError.invalidResponse }
        var items = [FileItem]()
        items.reserveCapacity(n)
        for _ in 0..<n {
            let path = try text()
            let name = try text()
            let kind = try text()
            let alloc = try u64()
            let size = try u64()
            let files = try u32()
            let modified = Int64(bitPattern: try u64())
            var findings = [String]()
            let count = try u32()
            guard count <= (bytes.count - offset) / 4 else { throw EbbClientError.invalidResponse }
            for _ in 0..<count { findings.append(try text()) }
            let note = try optional()
            let rule = try optional()
            let issue = try optional()
            let position = try take(1)
            let flags = bytes[position]
            guard flags < 8 else { throw EbbClientError.invalidResponse }
            items.append(
                FileItem(
                    path: path, name: name, kind: kind, alloc: alloc, bytes: size, files: files,
                    modified: modified, findings: findings, note: note, cloudProtected: flags & 1 != 0,
                    ruleProtection: rule, readOnlyVolume: flags & 2 != 0, onlineOnly: flags & 4 != 0,
                    recordedIssue: issue))
        }
        let result: Any
        switch frame {
        case 1: result = ChildrenResponse(path: root, items: items)
        case 2: result = FilesResponse(path: root, items: items)
        case 3: result = SearchResponse(items: items, scanId: root.isEmpty ? nil : root)
        case 4:
            guard let total = Int(exactly: try u64()), let matched = Int(exactly: try u64()),
                  let unreadable = Int(exactly: try u64()), let changed = Int(exactly: try u64())
            else { throw EbbClientError.invalidResponse }
            let last = try take(1)
            guard bytes[last] <= 1 else { throw EbbClientError.invalidResponse }
            result = DirectoryResponse(path: root, items: items, total: total, matched: matched,
                                       truncated: bytes[last] != 0, unreadable: unreadable, changed: changed)
        default: throw EbbClientError.invalidResponse
        }
        guard offset == bytes.count, let value = result as? T else { throw EbbClientError.invalidResponse }
        return value
    }
    static func decode<T>(_ data: Data, kind: UInt16, as type: T.Type) throws -> T {
        try data.withUnsafeBytes {
            var cursor = DesktopListDecoder(bytes: $0)
            return try cursor.parse(kind: kind, as: type)
        }
    }
}
