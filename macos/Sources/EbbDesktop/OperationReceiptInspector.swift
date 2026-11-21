import AppKit
import EbbCore
import SwiftUI

struct OperationReceiptInspector: View {
    @ObservedObject var store: EbbStore
    let receipt: OperationReceipt?
    let loading: Bool
    @State private var showDetails = false
    var body: some View {
        VStack(spacing: 0) {
            if let receipt {
                WorkspaceScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: receipt.symbol).frame(width: 15, alignment: .center).accessibilityHidden(true)
                                Text(receipt.statusTitle)
                            }.font(.system(size: 14, weight: .medium))
                                .foregroundStyle(receipt.needsAttention ? EbbTheme.orange : receipt.restored ? EbbTheme.tide : EbbTheme.muted)
                                .accessibilityElement(children: .combine)
                            Text(receipt.name).font(.system(size: 21, weight: .semibold)).lineLimit(3).truncationMode(.middle).textSelection(.enabled)
                            if let summary = receipt.appSummary {
                                Text(summary).font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).lineLimit(2).help(summary)
                            }
                            if !receipt.operation.path.isEmpty {
                                Text(receipt.operation.path).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(4).truncationMode(.middle).textSelection(.enabled).help(receipt.operation.path)
                            }
                        }
                        HStack(alignment: .top, spacing: 22) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Recorded").foregroundStyle(EbbTheme.muted)
                                Text(DiskFormat.date(receipt.operation.time)).help(receipt.operation.time)
                            }
                            Spacer(minLength: 0)
                            VStack(alignment: .trailing, spacing: 6) {
                                Text("Size").foregroundStyle(EbbTheme.muted)
                                Text(DiskFormat.bytes(receipt.operation.bytes)).monospacedDigit()
                            }
                        }.font(.system(size: 13))
                        Divider().opacity(0.5)
                        Text(explanation(receipt)).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                        if let error = receipt.operation.error, !error.isEmpty {
                            Text(error).font(.system(size: 14)).foregroundStyle(EbbTheme.orange).lineLimit(5).help(error).textSelection(.enabled)
                        }
                        if receipt.hasReceiptWarning {
                            Text(receipt.restored ? "The file was restored, but its history receipt wasn’t saved. This session keeps a temporary record." : "This history receipt wasn’t saved. Use Finder to inspect the item.")
                                .font(.system(size: 14)).foregroundStyle(EbbTheme.orange).fixedSize(horizontal: false, vertical: true)
                        }
                        DisclosureGroup("Receipt details", isExpanded: $showDetails) {
                            VStack(alignment: .leading, spacing: 14) {
                                detail("Action", receipt.actionTitle)
                                detail("Receipt", receipt.id)
                                detail("Review", receipt.operation.planId)
                                if let context = receipt.operation.appContext {
                                    detail("Recorded application", context.name)
                                    if let identifier = context.identifier, !identifier.isEmpty { detail("Recorded identifier", identifier) }
                                    if let program = context.program, !program.isEmpty { detail("Recorded connection", program) }
                                }
                                if let path = receipt.operation.trashUrl, !path.isEmpty { detail("Recorded Trash location", path) }
                                if let error = receipt.operation.error, !error.isEmpty { detail("Reported error", error) }
                                if let error = receipt.operation.logError, !error.isEmpty { detail("History error", error) }
                            }.padding(.top, 14)
                        }.font(.system(size: 13))
                    }.padding(22)
                }.id(receipt.id)
                Divider().opacity(0.5)
                HStack(spacing: 10) {
                    if receipt.restored && !receipt.operation.path.isEmpty {
                        Button("Show file") { store.reveal(receipt.operation.path) }
                    } else if let trash = receipt.trashLocation {
                        Button("Show in Trash") { store.reveal(trash) }
                    }
                    if !receipt.operation.path.isEmpty {
                        Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(receipt.operation.path, forType: .string) } label: { Image(systemName: "doc.on.doc").frame(height: 16) }
                            .help("Copy original location").accessibilityLabel("Copy original location")
                    }
                    Spacer(minLength: 0)
                    if receipt.canRestore {
                        Button { Task { await store.undo(receipt.operation) } } label: { Label("Put back", systemImage: "arrow.uturn.backward") }
                            .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.working || loading || store.client == nil)
                    }
                }.font(.system(size: 13)).padding(.horizontal, 18).frame(height: 64)
            } else {
                Spacer()
                Image(systemName: "doc.text.magnifyingglass").font(.system(size: 30)).foregroundStyle(EbbTheme.muted)
                Text("Choose a receipt").font(.system(size: 17, weight: .medium)).padding(.top, 10)
                Text("See what happened and the available actions.").font(.system(size: 14)).foregroundStyle(EbbTheme.muted).multilineTextAlignment(.center).padding(.horizontal, 35).padding(.top, 3)
                Spacer()
            }
        }.frame(maxHeight: .infinity).background(EbbTheme.paper)
    }
    private func detail(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.muted)
            Text(value.isEmpty ? "—" : value).font(.system(size: 13)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func explanation(_ receipt: OperationReceipt) -> String {
        if receipt.operation.result != "done" { return "The operation reported \(receipt.operation.result == "refused" ? "a refusal" : "a failure"). Review its details before trying again." }
        if receipt.restored { return "Returned to its original location." }
        if receipt.canRestore { return "Put this item back in its original folder while it remains in the Trash. Existing files won’t be replaced." }
        if receipt.trashLocation != nil { return "Use Finder to restore this item. This older receipt can’t verify an automatic restore." }
        return "This action has no automatic undo. Its receipt is kept here for your records."
    }
}
