import SwiftUI

struct NativeHelpView: View {
    @ObservedObject var store: EbbStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let access = FullDiskAccessGuide(access: store.status?.access)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("A quick guide to ebb").font(EbbTheme.strong(22))
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 22).padding(.top, 22)
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    EbbCard {
                        Text("Scan, explore, review").font(EbbTheme.strong(15))
                        Text("Scan this Mac or choose a folder. Browse shows where space goes; Clean up explains what can be removed and what it costs. Select items and review their exact locations before confirming.")
                        Text("Restore trashed files from More → Removed files. Tool commands and permanent deletion cannot be undone.").foregroundStyle(EbbTheme.secondary)
                    }
                    EbbCard {
                        Text("Full Disk Access").font(EbbTheme.strong(15))
                        Text(store.status?.sandboxed == true ? "Sample workspace · system permissions are not checked." : store.status?.fullDiskAccess == true ? "ebb can read protected Library folders." : "Without access, app containers, Mail and Messages may count as not visible.")
                        Text(access.target).font(.system(size: 14, weight: .medium))
                        if let path = access.path {
                            Text(path).font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                                .lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(path)
                        }
                        if store.status?.fullDiskAccess != true && store.status?.sandboxed != true {
                            Text(access.instruction)
                            HStack(spacing: 14) {
                                Button("Open Full Disk Access") { store.openPrivacySettings() }
                                if let path = access.path {
                                    Button("Show in Finder") { store.reveal(path) }
                                }
                            }
                        }
                    }
                    EbbCard {
                        Text("Reading the numbers").font(EbbTheme.strong(15))
                        Text("Allocated is the space a file occupies on disk. Unique excludes blocks shared with copies elsewhere. Shared space can remain after a copy is removed.")
                        Text("Not visible is disk space the scan cannot account for, including protected folders and filesystem data. It is not a cleanup estimate.")
                        Text("Age means the last recorded modification, not when you last opened a file.")
                    }
                    EbbCard {
                        Text("Keyboard").font(EbbTheme.strong(15))
                        Text("⌘K  Search files, folders and commands\n⌘1–9  Switch sections\n⌘R  Refresh results\n⇧⌘R  Scan again\nEsc  Close a sheet or command palette")
                            .font(EbbTheme.mono(12)).textSelection(.enabled)
                    }
                }.padding(.horizontal, 22).padding(.top, 2).padding(.bottom, 24)
            }
        }.frame(width: 680, height: 660).font(EbbTheme.body(13)).foregroundStyle(EbbTheme.ink)
            .background(EbbTheme.paper).buttonStyle(EbbButtonStyle())
    }
}
