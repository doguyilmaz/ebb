import Foundation

struct BenchmarkResult: Encodable {
    let kind: String
    let milliseconds: [Double]
    let totals: EnumerationTotals
    let peakRSSBytes: Int64
}
