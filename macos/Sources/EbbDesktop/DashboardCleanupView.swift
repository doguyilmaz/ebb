import EbbCore
import SwiftUI

struct DashboardCleanupView: View {
    @ObservedObject var store: EbbStore
    private var safe: [FindingView] { store.findings.filter { $0.canReview && $0.safety == "regenerable" } }
    private var caution: [FindingView] { store.findings.filter { $0.canReview && $0.safety == "caution" } }
    private var safeBytes: UInt64 { safe.reduce(0) { $0 + $1.bytes } }
    private var cautionBytes: UInt64 { caution.reduce(0) { $0 + $1.bytes } }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Image(systemName: "sparkles").foregroundStyle(EbbTheme.tide)
                Text("Potential cleanup").font(.system(size: 13, weight: .semibold))
                Spacer()
            }
            Text(DiskFormat.bytes(store.reclaimable)).font(EbbTheme.number(38)).monospacedDigit()
            GeometryReader { geometry in
                let total = Double(max(1, safeBytes + cautionBytes))
                Capsule().fill(EbbTheme.line.opacity(0.6))
                HStack(spacing: safeBytes > 0 && cautionBytes > 0 ? 3 : 0) {
                    let width = max(0, geometry.size.width - (safeBytes > 0 && cautionBytes > 0 ? 3 : 0))
                    if safeBytes > 0 { Capsule().fill(EbbTheme.tide).frame(width: width * Double(safeBytes) / total) }
                    if cautionBytes > 0 { Capsule().fill(EbbTheme.warning).frame(width: width * Double(cautionBytes) / total) }
                }
            }.frame(height: 5)
            summary("Rebuilds itself", bytes: safeBytes, color: EbbTheme.tide)
            summary("Check first", bytes: cautionBytes, color: EbbTheme.warning)
            Spacer(minLength: 0)
            Button {
                Task { await store.plan(.init(findingIds: safe.map(\.id), source: "ui")) }
            } label: {
                HStack { Text("Review rebuildable items"); Spacer(); Image(systemName: "arrow.right") }.font(.system(size: 13, weight: .semibold))
            }.buttonStyle(.borderedProminent).controlSize(.large).tint(EbbTheme.tide).disabled(safe.isEmpty || store.working)
            HStack {
                Text("Nothing runs before review.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                Spacer()
                Button("All findings") { store.findingsState.safety = "all"; store.findingsState.filter = ""; store.findingCategory = nil; store.section = .findings }
                    .buttonStyle(.borderless).font(.system(size: 13)).foregroundStyle(EbbTheme.tide)
            }
        }.padding(19).frame(width: 340, alignment: .leading)
            .background(EbbTheme.tide.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(EbbTheme.tide.opacity(0.18), lineWidth: 0.7))
    }

    private func summary(_ title: String, bytes: UInt64, color: Color) -> some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
            Spacer()
            Text(DiskFormat.bytes(bytes)).font(.system(size: 13, weight: .medium)).monospacedDigit()
        }
    }
}
