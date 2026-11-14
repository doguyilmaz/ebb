import EbbCore
import SwiftUI

struct RestoreNoticeView: View {
    let result: RestoreResult
    let reveal: () -> Void
    let scan: () -> Void
    let done: () -> Void
    var canScan = true
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("File restored", systemImage: "checkmark.circle.fill").font(.system(size: 19, weight: .semibold)).foregroundStyle(EbbTheme.tide)
            VStack(alignment: .leading, spacing: 7) {
                Text(URL(fileURLWithPath: result.operation.path).lastPathComponent).font(.system(size: 15, weight: .semibold)).lineLimit(2).truncationMode(.middle)
                Text(result.operation.path).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(3).truncationMode(.middle).textSelection(.enabled).help(result.operation.path)
                Text("Your file is back in its original location.").font(.system(size: 14))
            }
            if !result.receiptSaved {
                Text("The restore couldn’t be saved to history. This session keeps a temporary record.")
                    .font(.system(size: 14)).foregroundStyle(EbbTheme.orange).help(result.operation.logError ?? "")
            }
            if result.needsScan {
                Text("Space totals couldn’t be refreshed. Scan again to update them.")
                    .font(.system(size: 14)).foregroundStyle(EbbTheme.orange).help(result.scanError ?? "")
            }
            HStack(spacing: 12) {
                Button("Show file", action: reveal)
                if result.needsScan { Button("Scan again", action: scan).disabled(!canScan) }
                Spacer(minLength: 8)
                Button("Done", action: done)
            }.font(.system(size: 13))
        }.padding(22).frame(width: 390, alignment: .leading)
    }
}
