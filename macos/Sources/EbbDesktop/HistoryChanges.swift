import EbbCore
import SwiftUI

struct HistoryChanges: View {
    let diff: DiffResponse
    let limitedCoverage: Bool
    let open: (String) -> Void

    var body: some View {
        let allRows = HistoryChangeListing.rows(in: diff)
        let rows = Array(allRows.prefix(40))
        let maximum = Double(max(1, rows.map { $0.delta.magnitude }.max() ?? 1))
        if rows.isEmpty {
            Text(limitedCoverage ? "No recorded differences of 10 MB or more." : "No folder changes of 10 MB or more.")
                .foregroundStyle(EbbTheme.muted).padding(.vertical, 16)
        } else {
            ForEach(rows, id: \.path) { change in
                Button { open(change.path) } label: {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(URL(fileURLWithPath: change.path, isDirectory: true).lastPathComponent)
                                .font(EbbTheme.caption.weight(.medium)).lineLimit(1).truncationMode(.middle)
                            Text(change.path).font(EbbTheme.mono).foregroundStyle(EbbTheme.muted).lineLimit(1).truncationMode(.middle)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        GeometryReader { geometry in
                            RoundedRectangle(cornerRadius: 2).fill(change.delta > 0 ? EbbTheme.orange : EbbTheme.green)
                                .frame(width: geometry.size.width * Double(change.delta.magnitude) / maximum)
                        }.frame(width: 120, height: 5)
                        Text("\(change.delta > 0 ? "+" : "−")\(DiskFormat.bytes(change.delta.magnitude))")
                            .monospacedDigit().lineLimit(1).frame(minWidth: 85, alignment: .trailing).fixedSize()
                            .foregroundStyle(change.delta > 0 ? EbbTheme.orange : EbbTheme.green)
                    }.padding(.vertical, 7).contentShape(Rectangle())
                }.buttonStyle(.plain).help("\(DiskFormat.bytes(change.before)) → \(DiskFormat.bytes(change.after))")
            }
            if allRows.count > rows.count {
                Text("\(rows.count) of \(allRows.count) shown here · Open History for all changes")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).padding(.top, 8)
            }
        }
    }
}
