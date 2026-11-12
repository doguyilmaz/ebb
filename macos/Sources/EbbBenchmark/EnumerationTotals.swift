import Foundation

struct EnumerationTotals: Codable, Equatable {
    var files: UInt64 = 0
    var dirs: UInt64 = 1
    var links: UInt64 = 0
    var other: UInt64 = 0
    var problems: UInt64 = 0
    var alloc: UInt64 = 0
    var logical: UInt64 = 0
    var digest: UInt64 = 0
}
