import Foundation

enum SourceFlowColor {
    static func index(_ id: String) -> Int {
        let hash = id.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        return Int(hash % UInt64(EbbTheme.nativePalette.count))
    }
}
